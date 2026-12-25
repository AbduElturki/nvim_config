-- One Rex tab per git worktree: Neovim on the left, a coding agent on the right.
-- Set vim.g.worktree_agent to use an agent other than Claude Code.
local rex = require("rex")

local M = {}

---@class worktree.Item
---@field path string
---@field branch string
---@field main boolean The original checkout
---@field current boolean The one this Neovim is in
---@field changes integer Number of changed files
---@field window? string Rex tab that is open in it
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

---@return worktree.Item[]?
local function worktrees()
	local out = git({ "worktree", "list", "--porcelain" })
	if not out then
		return
	end
	local items = {} ---@type worktree.Item[]
	for _, entry in ipairs(vim.split(out, "\n\n", { trimempty = true })) do
		local path = assert(entry:match("^worktree ([^\n]+)"))
		-- Skip worktrees whose directory was deleted by hand
		if vim.uv.fs_stat(path) then
			items[#items + 1] = {
				path = path,
				branch = entry:match("\nbranch refs/heads/([^\n]+)") or "(detached)",
				main = #items == 0,
				current = false,
				changes = 0,
			}
		end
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
	for _, pane in ipairs(rex.panes()) do
		local item = containing(items, pane.process.cwd)
		if item then
			item.window = item.window or pane.window
			item.agent = item.agent or rex.agent_state(pane.id)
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

---@param path string
---@param label string
---@param task? string First prompt for the agent
local function open_tab(path, label, task)
	local out = rex.call({ "window", "new", label, "-c", path, "--json", "--", "nvim" })
	if not out then
		return
	end
	local editor = vim.json.decode(out).block_ids[1]
	local cmd =
		{ "split", "-b", editor, "--split=right", "--ratio=45", "--focus=false", "--label=agent", "-c", path, "--" }
	vim.list_extend(cmd, vim.g.worktree_agent or { "claude" })
	if task and task ~= "" then
		cmd[#cmd + 1] = task
	end
	rex.call(cmd)
end

---@param items worktree.Item[]
---@param branch string
local function tab_label(items, branch)
	return vim.fs.basename(items[1].path) .. ":" .. branch
end

---Create a worktree for a branch and open it in a new tab.
function M.new()
	local items = worktrees()
	if not items then
		return
	end
	vim.ui.input({ prompt = "Branch: " }, function(branch)
		branch = vim.trim(branch or "")
		if branch == "" then
			return
		end
		vim.ui.input({ prompt = "Task for the agent (optional): " }, function(task)
			if not task then
				return
			end
			local path = ("%s-worktrees/%s"):format(items[1].path, (branch:gsub("/", "-")))
			local exists = vim.system({ "git", "show-ref", "--verify", "--quiet", "refs/heads/" .. branch }):wait().code
				== 0
			local args = exists and { "worktree", "add", path, branch } or { "worktree", "add", "-b", branch, path }
			if git(args) then
				open_tab(path, tab_label(items, branch), vim.trim(task))
			end
		end)
	end)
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
			rex.call({ "window", "focus", item.window })
		else
			open_tab(item.path, tab_label(items, item.branch))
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
		if not confirmed or not git({ "worktree", "remove", item.path }) then
			return
		end
		if item.window then
			rex.call({ "window", "close", item.window })
		end
		require("session").forget(item.path)
		vim.notify("worktree: removed, branch " .. item.branch .. " kept")
	end)
end

---Show everything this worktree changed since it left the main checkout's
---branch, including uncommitted work.
function M.review()
	local items = worktrees()
	if not items then
		return
	end
	local here = containing(items, assert(vim.uv.fs_realpath(vim.fn.getcwd())))
	if not here or here.main then
		vim.cmd("DiffviewOpen")
		return
	end
	local base = git({ "merge-base", "HEAD", items[1].branch })
	if base then
		vim.cmd("DiffviewOpen " .. base)
	end
end

return M
