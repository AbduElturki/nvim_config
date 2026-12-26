-- Git worktrees with a coding agent in each. The Rex side, which creates them
-- and opens their tabs, is in ~/.config/rex/tasks.lua.
local rex = require("rex")

local M = {}

---@class worktree.Item
---@field path string
---@field branch string
---@field main boolean The original checkout
---@field current boolean The one this Neovim is in
---@field changes integer Number of changed files
---@field window? string Rex tab that is open in it
---@field session? { session_id: string, label: string }
---@field hidden rex.Pane[] Panes in it that are running outside any tab
---@field agent? string State of its agent, such as "working"

---@param args string[]
---@return string? output nil after reporting an error
local function git(args)
	local out = vim.system(vim.list_extend({ "git" }, args), { text = true }):wait()
	if out.code == 0 then
		return vim.trim(out.stdout)
	end
	vim.notify("git: " .. vim.trim(out.stderr), vim.log.levels.ERROR)
end

---Run the script that Rex uses too.
---@param ... string
---@return string? output nil after reporting an error
local function task(...)
	local out = vim.system({ vim.fs.dirname(vim.fn.stdpath("config")) .. "/rex/task", ... }, { text = true }):wait()
	if out.code == 0 then
		return vim.trim(out.stdout)
	end
	vim.notify("worktree: " .. vim.trim(out.stderr), vim.log.levels.ERROR)
end

---@return worktree.Item[]?
local function worktrees()
	local out = task("list")
	if not out then
		return
	end
	local items = {} ---@type worktree.Item[]
	for path, branch in out:gmatch("([^\t\n]+)\t([^\n]+)") do
		items[#items + 1] = {
			path = path,
			branch = branch,
			main = #items == 0,
			current = false,
			changes = 0,
			hidden = {},
		}
	end
	return items
end

---The worktree that contains a directory. The longest match wins, because
---worktrees can be nested inside the main checkout.
---@param items worktree.Item[]
---@param dir string
---@return worktree.Item?
local function containing(items, dir)
	local best
	for _, item in ipairs(items) do
		if vim.fs.relpath(item.path, dir) and (not best or #item.path > #best.path) then
			best = item
		end
	end
	return best
end

---Add changes, tabs and agent states.
---@param items worktree.Item[]
local function add_status(items)
	local here = containing(items, assert(vim.uv.fs_realpath(vim.fn.getcwd())))
	if here then
		here.current = true
	end
	for _, item in ipairs(items) do
		local out = git({ "-C", item.path, "status", "--porcelain" }) or ""
		item.changes = #vim.split(out, "\n", { trimempty = true })
	end
	for _, pane in ipairs(rex.panes(true)) do
		local item = containing(items, pane.process.cwd)
		if item then
			item.window = item.window or pane.window
			item.session = item.session or pane.session
			if not pane.window then
				table.insert(item.hidden, pane)
			end
			item.agent = item.agent or rex.agent_state(pane.id, pane.session.session_id)
		end
	end
end

---@param items worktree.Item[]
---@param prompt string
---@param callback fun(item: worktree.Item)
local function pick(items, prompt, callback)
	if #items == 0 then
		vim.notify("worktree: no other worktrees")
		return
	end
	local width = 0
	for _, item in ipairs(items) do
		width = math.max(width, #item.branch)
	end
	vim.ui.select(items, {
		prompt = prompt,
		format_item = function(item)
			return ("%s %-" .. width .. "s  %-14s %s"):format(
				item.current and "*" or " ",
				item.branch,
				item.agent or (item.window and "open" or "-"),
				item.changes > 0 and item.changes .. " changed" or "clean"
			)
		end,
	}, function(item)
		if item then
			callback(item)
		end
	end)
end

---Open a new worktree, with an agent, in a background tab.
function M.new()
	local items = worktrees()
	if not items then
		return
	end
	vim.ui.input({ prompt = "Name of the new worktree: " }, function(name)
		if not name or not name:find("%S") then
			return
		end
		local out = rex.action("new_task", { project = items[1].path, name = name })
		if out then
			local tab = vim.json.decode(out)
			vim.notify(("worktree: opened %s in session %s"):format(tab.branch, tab.session))
		end
	end)
end

---Only the Rex app can change which session it shows, so say where to go.
---@param session { label: string, session_id: string }
local function show_session(session)
	if session.session_id ~= rex.session_id() then
		-- Wait for the picker to close, as that clears messages
		vim.defer_fn(function()
			vim.notify(("worktree: it is in the Rex session %s"):format(session.label))
		end, 100)
	end
end

---Go to a worktree's tab, opening one if needed.
function M.switch()
	local items = worktrees()
	if not items then
		return
	end
	add_status(items)
	pick(items, "Worktree", function(item)
		if item.window then
			rex.call({ "window", "focus", item.window, "-s", item.session.session_id })
			show_session(item.session)
		else
			local out = rex.action("open_task", { path = item.path })
			if out then
				local tab = vim.json.decode(out)
				show_session({ label = tab.session, session_id = tab.session_id })
			end
		end
	end)
end

---Remove a worktree and close its tab. Git refuses if it has uncommitted or
---untracked files. The branch is kept.
function M.remove()
	local items = worktrees()
	if not items then
		return
	end
	add_status(items)
	items = vim.tbl_filter(function(item)
		return not item.main and not item.current
	end, items)
	pick(items, "Remove worktree", function(item)
		local question = ("Remove worktree %s?\n%s\nThis also deletes ignored files such as .env%s."):format(
			item.branch,
			item.path,
			item.window and " and closes its tab, ending the agent" or ""
		)
		local confirmed = vim.fn.confirm(question, "&Remove\n&Cancel", 2) == 1
		vim.cmd.redraw() -- clear the question, or the next message asks for Enter
		if not confirmed or not task("finish", item.path) then
			return
		end
		if item.window then
			rex.call({ "window", "close", item.window, "-s", item.session.session_id })
		end
		for _, pane in ipairs(item.hidden) do
			rex.call({ "block", "close", pane.id, "-s", pane.session.session_id })
		end
		require("pr").forget(item.path)
		vim.notify("worktree: removed, branch " .. item.branch .. " kept")
	end)
end

---Diffview never lists untracked files when comparing with a commit, which would
---hide files an agent has just created. Lift that restriction.
local function show_untracked_files()
	local ok, adapter = pcall(function()
		return require("diffview.vcs.adapters.git").GitAdapter
	end)
	if not ok or type(adapter.show_untracked) ~= "function" then
		vim.notify("worktree: new files may be missing from this review", vim.log.levels.WARN)
		return
	end
	local original = adapter.show_untracked
	adapter.show_untracked = function(self, opt)
		local local_rev = require("diffview.vcs.rev").RevType.LOCAL
		if opt and opt.revs and opt.revs.right.type == local_rev then
			opt = vim.tbl_extend("force", {}, opt)
			opt.revs = nil
		end
		return original(self, opt)
	end
	show_untracked_files = function() end
end

---The branch that a pull request from this worktree would go to.
---@param items worktree.Item[]
---@param here worktree.Item
---@return string?
local function target_branch(items, here)
	-- Tasks branch off from whatever the main checkout is on
	if not here.main and items[1].branch ~= "detached" then
		return items[1].branch
	end
	local function exists(ref)
		return vim.system({ "git", "rev-parse", "--verify", "--quiet", ref }):wait().code == 0
	end
	local head = vim.system({ "git", "symbolic-ref", "--short", "refs/remotes/origin/HEAD" }, { text = true }):wait()
	if head.code == 0 then
		return vim.trim(head.stdout)
	end
	for _, name in ipairs({ "main", "master" }) do
		if exists("refs/heads/" .. name) then
			return name
		end
	end
end

---Review everything on this branch, including uncommitted work, as a pull
---request would show it. On the target branch itself, review uncommitted work.
function M.review()
	local items = worktrees()
	if not items then
		return
	end
	local here = containing(items, assert(vim.uv.fs_realpath(vim.fn.getcwd())))
	local target = here and target_branch(items, here)
	show_untracked_files()
	if not here or not target or target:gsub("^origin/", "") == here.branch then
		require("pr").open()
		return
	end
	local base = git({ "merge-base", "HEAD", target })
	if base then
		require("pr").open(base)
	end
end

return M
