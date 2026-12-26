-- Tasks: each one is a git worktree with its own tab, in a session named after
-- the project. A tab has Neovim on top, and the coding agent and a shell below.
-- In a folder without git, the agent works in the folder itself.
--
-- Worktrees live next to the project: ~/Workspace/app-worktrees/fix-login
--
-- A project can have a setup script, setup/<project>.sh in this directory. It
-- runs in each new worktree before the agent starts, with $MAIN set to the
-- original checkout. "Task: Edit Project Setup" creates one.

local agent = { "claude" }
local agent_continue = { "claude", "--continue" }
local projects_dir = os.getenv("HOME") .. "/Workspace"
local editor_share = 0.62 -- height of Neovim in a tab

local terminal = "com.superlogical.terminal"
local shell = terminal .. ".shell"

---Return a result, or fail the action with its error message.
local function check(result, err)
	if result == nil then
		error(err, 0)
	end
	return result
end

local function git(dir, ...)
	local r = check(rex.exec({ "git", "-C", dir, ... }, { timeout = 300 }))
	if not r.ok then
		return nil, (r.stderr:gsub("%s+$", ""))
	end
	return (r.stdout:gsub("%s+$", ""))
end

local function basename(path)
	return path:match("([^/]+)/*$")
end

---The original checkout that a directory belongs to, even from a worktree.
local function project_root(dir)
	local out, err = git(dir, "worktree", "list", "--porcelain")
	if not out then
		return nil, err
	end
	return out:match("^worktree ([^\n]+)")
end

---The original checkout, or the folder itself if it isn't in a git repository.
---@return string root
---@return boolean is_git
local function project_folder(dir)
	local root, err = project_root(dir)
	-- With any other error, don't let an agent loose outside a worktree
	if not root and not err:find("not a git repository", 1, true) then
		error(err, 0)
	end
	return root or dir, root ~= nil
end

---The directory of the program running in a pane.
local function pane_dir(block_id)
	local process = block_id and rex.block.call(terminal, "process", { block_id = block_id })
	return process and process.foreground and process.foreground.cwd
end

---Turn "Fix the login redirect!" into "fix-the-login-redirect".
local function slug(text)
	local words = {}
	for word in text:lower():gmatch("[a-z0-9]+") do
		words[#words + 1] = word
		if #words == 5 then
			break
		end
	end
	return #words > 0 and table.concat(words, "-"):sub(1, 50) or "task"
end

local function exists(path)
	return rex.exec({ "test", "-e", path }).ok
end

local function setup_script(root)
	return os.getenv("HOME") .. "/.config/rex/setup/" .. basename(root) .. ".sh"
end

---Whether Claude Code has a conversation to continue in a directory. It keeps
---them in a folder named after the path. --continue fails without one.
local function has_conversation(path)
	local dir = os.getenv("HOME") .. "/.claude/projects/" .. path:gsub("[^%w]", "-")
	local found = rex.exec({ "find", dir, "-maxdepth", "1", "-name", "*.jsonl" }, { stderr = false })
	return found ~= nil and found.stdout ~= ""
end

-- Runs in the agent's pane, so that its output is visible and a slow install
-- doesn't hold up anything else.
local with_setup = [[
export MAIN="$1"; script="$2"; shift 2
echo "Setting up the worktree with $script"
sh -e "$script" || {
  printf '\nSetup failed. Press Enter to start the agent anyway. '
  read -r _
}
unset MAIN
exec "$@"
]]

---The name of a project's session. Two projects can have the same folder name,
---so one that is nested deeper also gets its parent's.
local function session_name(root)
	local name = basename(root)
	local top = projects_dir .. "/" .. name
	if root ~= top and exists(top) then
		name = basename(root:match("^(.*)/")) .. "/" .. name
	end
	return name
end

local function find_session(name)
	for _, session in ipairs(check(rex.call("session.list", {})).sessions or {}) do
		if session.label == name then
			return session.session_id
		end
	end
end

---Call a method on any session. An action itself can only change the one it was
---started in, but the rex command can change them all.
local function call_session(method, args)
	local program = os.getenv("HOME")
		.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current"
		.. "/Rex Server.app/Contents/MacOS/rex"
	local endpoint = check(rex.call("server.status", {})).listeners[1].endpoint
	local result = check(rex.exec({
		exists(program) and program or "rex",
		"-S",
		endpoint,
		"api",
		"call",
		method,
		"-",
	}, { stdin = rex.json.encode(args), timeout = 15 }))
	if not result.ok then
		return nil, (result.stderr:gsub("%s+$", ""))
	end
	return rex.json.decode(result.stdout)
end

local function pane(label, command, cwd)
	if command then
		-- The theme's colors are for Rex's frame, see paint.zsh
		command = { "sh", "-c", [[printf '\033]10;#f4f7fa\007\033]11;#1a1d23\007'; exec "$@"]], "sh", unpack(command) }
	end
	return rex.layout.block({ flavor = shell, label = label, options = { command = command, cwd = cwd } })
end

---Whether an action was started in the app, by a key or the command palette.
local function in_app(ctx)
	return ctx.origin == "key" or ctx.origin == "palette"
end

---Show a tab in the app. Neovim's calls have no app to show it in.
local function go_to(ctx, session, window)
	if in_app(ctx) then
		rex.client.queue("session.select", { session_id = session, window_id = window })
	end
end

---Open a tab for a checkout in its project's session: Neovim on top, the agent
---and a shell below. A new worktree is set up first.
local function open_tab(ctx, root, path, label, is_new, focus)
	local command = { unpack(not is_new and has_conversation(path) and agent_continue or agent) }
	if is_new then
		local script = setup_script(root)
		if exists(script) then
			command = { "sh", "-c", with_setup, "setup", root, script, unpack(command) }
		end
	end
	local layout = rex.layout.vertical(
		editor_share,
		pane("editor", { "nvim" }, path),
		rex.layout.horizontal(0.5, pane("agent", command, path), pane("shell", nil, path))
	)
	label = label:sub(1, 128)

	local name = session_name(root)
	local session, window = find_session(name), nil
	if session then
		window = check(call_session("session.new_window", {
			session_id = session,
			window_label = label,
			focus = focus,
			layout = layout,
		}))
	else
		local created = check(rex.call("session.create", {
			label = name,
			initial_windows = { { window_label = label, layout = layout } },
		}))
		session, window = created.session_id, created.initial_windows[1]
	end
	if focus then
		check(call_session("session.focus_block", { session_id = session, block_id = window.block_ids[2] }))
		go_to(ctx, session, window.window_id)
	end
	return { session = name, session_id = session, window_id = window.window_id }
end

---Go to the tab of a checkout, opening one if needed.
local function open_checkout(ctx, root, path, is_git)
	local branch = is_git and git(path, "branch", "--show-current") or ""
	local label = branch ~= "" and branch or is_git and "detached" or basename(path)
	local name = session_name(root)
	local session = find_session(name)
	-- shortcut: finds the tab by its label, so switching branch there opens a
	-- second one. Compare the directories of the panes if that gets annoying.
	for _, window in ipairs(session and check(call_session("session.view", { session_id = session })).windows or {}) do
		if window.label == label then
			go_to(ctx, session, window.window_id)
			return { session = name, session_id = session, window_id = window.window_id }
		end
	end
	return open_tab(ctx, root, path, label, false, true)
end

---Ask which checkout of a project to open, if it has worktrees.
---@return string? path
local function pick_checkout(root)
	local session = find_session(session_name(root))
	local open = {}
	for _, window in ipairs(session and check(call_session("session.view", { session_id = session })).windows or {}) do
		open[window.label or ""] = true
	end
	local items = {}
	for entry in (check(git(root, "worktree", "list", "--porcelain")) .. "\n\n"):gmatch("(.-)\n\n") do
		local path = entry:match("^worktree ([^\n]+)")
		local branch = entry:match("\nbranch refs/heads/([^\n]+)") or "detached"
		-- Skip worktrees whose directory was deleted by hand
		if path and exists(path) then
			items[#items + 1] = {
				id = path,
				title = branch,
				subtitle = path,
				detail = (path == root and "project folder, " or "") .. (open[branch] and "open" or "closed"),
				icon = "folder",
			}
		end
	end
	if #items < 2 then
		return root
	end
	return rex.ui.pick({ title = "Open in " .. basename(root), placeholder = "Filter worktrees", items = items })
end

---Open a project, or the worktree of it that the user picks.
local function open_folder(ctx, root, is_git)
	local path = is_git and pick_checkout(root) or not is_git and root
	return path and open_checkout(ctx, root, path, is_git) or nil
end

---Ask for a project: a folder in projects_dir, a repository deeper in it, or any
---path that is typed. The one in the focused pane comes first.
local function pick_project(ctx, title)
	local items, seen = {}, {}
	local function add(path, detail)
		if path and not seen[path] then
			seen[path] = true
			items[#items + 1] = { id = path, title = basename(path), subtitle = path, detail = detail, icon = "folder" }
		end
	end
	local dir = pane_dir(ctx.block_id)
	if dir and dir ~= os.getenv("HOME") then
		add(project_folder(dir), "current")
	end
	local paths = {}
	local folders = check(rex.exec({
		"find",
		projects_dir,
		"-mindepth",
		"1",
		"-maxdepth",
		"1",
		"-type",
		"d",
		"!",
		"-name",
		".*",
		"!",
		"-name",
		"*-worktrees",
	}))
	for path in folders.stdout:gmatch("[^\n]+") do
		paths[#paths + 1] = path
	end
	-- A .git directory marks a repository. In a worktree it is a file.
	local found = check(rex.exec({
		"find",
		projects_dir,
		"-maxdepth",
		"3",
		"-name",
		".git",
		"-type",
		"d",
		"-prune",
	}))
	for path in found.stdout:gmatch("([^\n]+)/%.git") do
		paths[#paths + 1] = path
	end
	table.sort(paths)
	for _, path in ipairs(paths) do
		add(path)
	end
	local picked = rex.ui.pick({
		title = title or "New worktree in",
		placeholder = "Filter, or type the path of a folder",
		items = items,
		allow_other = true,
	})
	if type(picked) ~= "table" then
		return picked
	end
	local typed = picked.text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^~", os.getenv("HOME"))
	local path = typed:sub(1, 1) == "/" and typed or projects_dir .. "/" .. typed
	-- Resolve "..", symlinks and a trailing slash
	local real = check(rex.exec({ "sh", "-c", 'cd -- "$1" && pwd -P', "sh", path }))
	if not real.ok then
		error("No folder at " .. path, 0)
	end
	return (real.stdout:gsub("\n$", ""))
end

rex.action({
	name = "new_task",
	title = "Task: New Worktree…",
	description = "Open a new git worktree with Neovim, an agent and a shell",
	category = "Tasks",
	keywords = "agent worktree claude",
	args = { project = "string?", name = "string?", focus = "boolean?" },
	run = function(ctx, args)
		local project = args.project or pick_project(ctx)
		if not project then
			return
		end
		local root, is_git = project_folder(project)
		if not is_git then
			-- Nothing to make a worktree of
			return open_folder(ctx, root, false)
		end
		local title = args.name
			or rex.ui.input({
				title = "New worktree of " .. basename(root),
				placeholder = "Name of the branch, such as fix login",
				confirm = "Create",
			})
		if not title or not title:find("%S") then
			return
		end

		local name = slug(title)
		local branch, path, n = name, nil, 1
		while true do
			path = root .. "-worktrees/" .. branch
			if not git(root, "show-ref", "--verify", "--quiet", "refs/heads/" .. branch) and not exists(path) then
				break
			end
			n = n + 1
			branch = name .. "-" .. n
		end
		check(git(root, "worktree", "add", "-b", branch, path))
		-- From Rex, go to the new tab. Neovim asks for it in the background.
		local focus = args.focus
		if focus == nil then
			focus = in_app(ctx)
		end
		local tab = open_tab(ctx, root, path, branch, true, focus)
		return { branch = branch, path = path, window_id = tab.window_id, session = tab.session }
	end,
})

rex.action({
	name = "open_task",
	title = "Task: Open Worktree",
	description = "Open a tab with an agent in an existing worktree",
	category = "Tasks",
	args = { path = "string" },
	run = function(ctx, args)
		local root = check(project_root(args.path))
		local branch = git(args.path, "branch", "--show-current")
		return open_tab(ctx, root, args.path, branch ~= "" and branch or "detached", false, true)
	end,
})

rex.action({
	name = "open_folder",
	title = "Task: Open Folder…",
	description = "Open a project's own folder, or one of its worktrees",
	category = "Tasks",
	args = { project = "string?" },
	run = function(ctx, args)
		local project = args.project or pick_project(ctx, "Open")
		if project then
			return open_folder(ctx, project_folder(project))
		end
	end,
})

rex.action({
	name = "open_project",
	title = "Task: Go to Project…",
	description = "Go to a project's session, creating it if needed",
	category = "Tasks",
	args = { project = "string?" },
	run = function(ctx, args)
		local project = args.project or pick_project(ctx, "Go to project")
		if not project then
			return
		end
		local root, is_git = project_folder(project)
		local name = session_name(root)
		local session = find_session(name)
		if session then
			go_to(ctx, session)
			return { session = name }
		end
		return open_folder(ctx, root, is_git)
	end,
})

rex.action({
	name = "edit_setup",
	title = "Task: Edit Project Setup…",
	description = "Edit the script that prepares new worktrees of a project",
	category = "Tasks",
	args = { project = "string?" },
	run = function(ctx, args)
		local project = args.project or pick_project(ctx, "Setup for")
		if not project then
			return
		end
		local script = setup_script(check(project_root(project)))
		if not exists(script) then
			check(rex.exec({ "mkdir", "-p", (script:match("^(.*)/")) }))
			local file = assert(io.open(script, "w"))
			file:write([[
# Runs in each new worktree before the agent starts.
# $MAIN is the original checkout. Remove the # from the lines you need.

# cp "$MAIN/.env" .
# npm install
# uv sync
# cmake -B build -DCMAKE_BUILD_TYPE=Debug
]])
			file:close()
		end
		check(rex.session.new_window({
			window_label = "setup",
			layout = rex.layout.block({ flavor = shell, options = { command = { "nvim", script } } }),
		}))
	end,
})

---The outermost split of a tab, or its only pane.
local function whole_tab(window_id)
	for _, window in ipairs(check(rex.session.view({})).windows) do
		if window.window_id == window_id then
			for _, layer in ipairs(window.layers) do
				if layer.kind == "tiled" then
					return layer.layout.split_id or layer.layout.block_id
				end
			end
		end
	end
	error("The focused pane isn't in a tab", 0)
end

---Add a pane across the whole top of a tab.
local function add_on_top(window_id, layout)
	return check(rex.session.new_split({
		anchor_id = whole_tab(window_id),
		direction = "vertical",
		side = "before",
		ratio = editor_share,
		focus = true,
		layout = layout,
	})).block_ids[1]
end

---Show Neovim above the other panes. Returns its block, and whether it was started.
local function show_editor(ctx, extra)
	local dir = pane_dir(ctx.block_id)
	if not dir then
		error("The focused pane has no running program", 0)
	end
	local root = git(dir, "rev-parse", "--show-toplevel") or dir

	local here
	local blocks = check(rex.session.list_blocks({})).blocks
	for _, block in ipairs(blocks) do
		if block.block_id == ctx.block_id then
			here = block.window_id
		end
	end
	local hidden
	for _, block in ipairs(blocks) do
		if block.creator_name == terminal then
			if block.window_id and block.window_id == here then
				local process = rex.block.call(terminal, "process", { block_id = block.block_id })
				if process and process.foreground and process.foreground.name == "nvim" then
					return block.block_id, "visible"
				end
			elseif not block.window_id and block.label == "editor" and pane_dir(block.block_id) == root then
				hidden = block.block_id
			end
		end
	end

	if hidden then
		-- Only new panes can span the tab, so let Neovim take the place of one
		local place = add_on_top(here, pane("place", { "cat" }))
		check(rex.session.move_block({ block_id = hidden, anchor_block_id = place }))
		check(rex.call("block.close", { session_id = ctx.session_id, block_id = place }))
		rex.session.focus_block({ block_id = hidden })
		return hidden, "restored"
	end

	local command = { "nvim" }
	for _, arg in ipairs(extra or {}) do
		command[#command + 1] = arg
	end
	return add_on_top(here, pane("editor", command, root)), "started"
end

rex.action({
	name = "toggle_editor",
	title = "Task: Show or Hide Neovim",
	description = "Open Neovim above the agent. Hiding it keeps it running.",
	category = "Tasks",
	run = function(ctx)
		local block, state = show_editor(ctx)
		if state ~= "visible" then
			return
		end
		-- Hiding the only pane would close the tab
		local panes = 0
		local blocks = check(rex.session.list_blocks({})).blocks
		local window
		for _, b in ipairs(blocks) do
			if b.block_id == block then
				window = b.window_id
			end
		end
		for _, b in ipairs(blocks) do
			if b.window_id == window then
				panes = panes + 1
			end
		end
		if panes < 2 then
			error("Neovim is the only pane in this tab", 0)
		end
		check(rex.session.set_block_label({ block_id = block, label = "editor" }))
		check(rex.session.detach_block({ block_id = block }))
	end,
})

rex.action({
	name = "review_task",
	title = "Task: Review Changes",
	description = "Open Neovim on everything this worktree changed",
	category = "Tasks",
	run = function(ctx)
		local review = "lua require('worktree').review()"
		local block, state = show_editor(ctx, { "-c", "lua vim.schedule(function() require('worktree').review() end)" })
		if state ~= "started" then
			rex.session.focus_block({ block_id = block })
			-- Ctrl-\ Ctrl-N returns to normal mode from any mode
			check(rex.block.call(terminal, "write", { block_id = block, data = "\28\14:" .. review .. "\r" }))
		end
	end,
})

-- Counts the files with unsaved changes in every Neovim that is in $1
local count_unsaved = [[
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
for socket in "$(getconf DARWIN_USER_TEMP_DIR)nvim.$(id -un)"/*/nvim.*.0; do
  [ -S "$socket" ] || continue
  pid=${socket%.0}; pid=${pid##*.}
  cwd=$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')
  case $cwd/ in "$1"/*)
    nvim --server "$socket" --remote-expr "len(getbufinfo({'bufmodified': 1}))" </dev/null || exit 1
    echo ;;
  esac
done]]

---Forget what Neovim remembers about a worktree: open files and viewed marks.
local forget = [[
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin" WORKTREE="$1" nvim --headless \
  -c "lua require('session').forget(vim.env.WORKTREE); require('pr').forget(vim.env.WORKTREE)" -c 'qa!' </dev/null]]

rex.action({
	name = "finish_task",
	title = "Task: Finish…",
	description = "Remove this worktree and close its tab, once everything is committed",
	category = "Tasks",
	args = { how = "string?" },
	run = function(ctx, args)
		local dir = pane_dir(ctx.block_id)
		local path = dir and git(dir, "rev-parse", "--show-toplevel")
		local root = path and project_root(path)
		if not root or path == root then
			error("This tab isn't in a worktree, so there is nothing to remove", 0)
		end

		local changes = check(git(path, "status", "--porcelain"))
		if changes ~= "" then
			local _, count = changes:gsub("[^\n]+", "")
			error("Uncommitted files: " .. count .. ". Commit or discard them first", 0)
		end
		local unsaved = check(rex.exec({ "sh", "-c", count_unsaved, "sh", path }, { timeout = 10 }))
		if not unsaved.ok then
			error("Neovim didn't answer, so it may have unsaved files. Save and close it first", 0)
		elseif unsaved.stdout:find("[1-9]") then
			error("Neovim has unsaved files. Save them first", 0)
		end

		local branch = check(git(path, "branch", "--show-current"))
		local unpushed = tonumber(check(git(path, "rev-list", "--count", "HEAD", "--not", "--remotes")))
		local merged = git(path, "merge-base", "--is-ancestor", "HEAD", check(git(root, "rev-parse", "HEAD"))) ~= nil
		if branch == "" and not merged then
			error("This worktree has no branch, so its commits would be lost. Create one first", 0)
		end

		local ignored = {}
		for name in check(git(path, "status", "--porcelain", "--ignored")):gmatch("!! ([^\n]+)") do
			ignored[#ignored + 1] = name
		end
		local also = "Closes this tab and its agent"
		if #ignored > 0 then
			also = also .. ". Deletes " .. table.concat(ignored, ", ", 1, math.min(#ignored, 4))
			also = also .. (#ignored > 4 and (" and %d more"):format(#ignored - 4) or "")
		end

		local items = {}
		local function add(id, title, detail)
			items[#items + 1] = { id = id, title = title, subtitle = also, detail = detail }
		end
		if merged then
			if branch ~= "" then
				add("delete", "Remove the worktree and its branch", "already merged")
			end
		elseif unpushed > 0 and git(root, "remote") ~= "" then
			add("push", "Push the branch, then remove the worktree", unpushed .. " not pushed")
		end
		add("keep", branch ~= "" and "Remove the worktree, keep the branch" or "Remove the worktree")
		local how = args.how
			or rex.ui.pick({ title = "Finish " .. (branch ~= "" and branch or basename(path)), items = items })
		local offered = false
		for _, item in ipairs(items) do
			offered = offered or item.id == how
		end
		if not how then
			return
		elseif not offered then
			error("Can't finish this task with " .. how, 0)
		end

		local window
		local hidden = {}
		for _, block in ipairs(check(rex.session.list_blocks({})).blocks) do
			if block.block_id == ctx.block_id then
				window = block.window_id
			elseif not block.window_id and block.creator_name == terminal and pane_dir(block.block_id) == path then
				hidden[#hidden + 1] = block.block_id
			end
		end

		if how == "push" then
			check(git(path, "push", "-u", "origin", branch))
		end
		check(git(root, "worktree", "remove", path))
		if how == "delete" then
			check(git(root, "branch", "-d", branch))
		end
		rex.exec({ "sh", "-c", forget, "sh", path }, { timeout = 10 })
		for _, block in ipairs(hidden) do
			call_session("block.close", { session_id = ctx.session_id, block_id = block })
		end
		-- An empty session would stay in the sidebar
		if #check(rex.session.view({})).windows == 1 then
			check(call_session("session.destroy", { session_id = ctx.session_id }))
		else
			check(call_session("session.close_window", { session_id = ctx.session_id, window_id = window }))
		end
		return { removed = path, branch = branch, how = how }
	end,
})

rex.bind("ctrl+s>n", "new_task")
rex.bind("ctrl+s>o", "open_folder")
rex.bind("ctrl+s>p", "open_project")
rex.bind("ctrl+s>d", "finish_task")
rex.bind("ctrl+s>e", "toggle_editor")
rex.bind("ctrl+s>v", "review_task")
