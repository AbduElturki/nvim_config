-- Tasks: each one is a git worktree with its own tab, where a coding agent runs.
-- Neovim opens beside the agent when you want to look or edit.
--
-- Worktrees live next to the project: ~/Workspace/app-worktrees/fix-login
--
-- A project can have a setup script, setup/<project>.sh in this directory. It
-- runs in each new worktree before the agent starts, with $MAIN set to the
-- original checkout. "Task: Edit Project Setup" creates one.

local agent = { "claude" }
local agent_continue = { "claude", "--continue" }
local projects_dir = os.getenv("HOME") .. "/Workspace"

local terminal = "com.superlogical.terminal"
local shell = terminal .. ".shell"

---Return a result, or fail the action with its error message.
local function check(result, err)
  if result == nil then error(err, 0) end
  return result
end

local function git(dir, ...)
  local r = check(rex.exec({ "git", "-C", dir, ... }, { timeout = 30 }))
  if not r.ok then return nil, (r.stderr:gsub("%s+$", "")) end
  return (r.stdout:gsub("%s+$", ""))
end

local function basename(path)
  return path:match("([^/]+)/*$")
end

---The original checkout that a directory belongs to, even from a worktree.
local function project_root(dir)
  local out, err = git(dir, "worktree", "list", "--porcelain")
  if not out then return nil, err end
  return out:match("^worktree ([^\n]+)")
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
    if #words == 5 then break end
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

---Open a tab for a worktree with the agent in it.
local function open_tab(root, path, branch, task, focus)
  local command = { unpack(not task and has_conversation(path) and agent_continue or agent) }
  if task then
    -- A leading dash would be read as an option
    command[#command + 1] = task:gsub("^%-", " -")
    local script = setup_script(root)
    if exists(script) then
      command = { "sh", "-c", with_setup, "setup", root, script, unpack(command) }
    end
  end
  return check(rex.session.new_window{
    window_label = (basename(root) .. ":" .. branch):sub(1, 128),
    focus = focus,
    layout = rex.layout.block{
      flavor = shell,
      label = "agent",
      options = { command = command, cwd = path },
    },
  })
end

---Ask for a project. The one in the focused pane comes first.
local function pick_project(ctx, title)
  local items, seen = {}, {}
  local function add(path, detail)
    if path and not seen[path] then
      seen[path] = true
      items[#items + 1] = { id = path, title = basename(path), subtitle = path, detail = detail, icon = "folder" }
    end
  end
  local dir = pane_dir(ctx.block_id)
  add(dir and project_root(dir), "current")
  -- A .git directory marks a project. In a worktree it is a file.
  local found = check(rex.exec{
    "find", projects_dir, "-maxdepth", "3", "-name", ".git", "-type", "d", "-prune",
  })
  local paths = {}
  for path in found.stdout:gmatch("([^\n]+)/%.git") do paths[#paths + 1] = path end
  table.sort(paths)
  for _, path in ipairs(paths) do add(path) end
  return rex.ui.pick{ title = title or "New task in", placeholder = "Filter projects", items = items }
end

rex.action{
  name = "new_task",
  title = "Task: New…",
  description = "Start an agent on a task in its own git worktree",
  category = "Tasks",
  keywords = "agent worktree claude",
  args = { project = "string?", task = "string?", focus = "boolean?" },
  run = function(ctx, args)
    local project = args.project or pick_project(ctx)
    if not project then return end
    local task = args.task or rex.ui.input{
      title = "Task for " .. basename(project),
      placeholder = "What should the agent do?",
      confirm = "Start",
    }
    if not task or not task:find("%S") then return end

    local root = check(project_root(project))
    local name = slug(task)
    local branch, path, n = name, nil, 1
    while true do
      path = root .. "-worktrees/" .. branch
      if not git(root, "show-ref", "--verify", "--quiet", "refs/heads/" .. branch) and not exists(path) then break end
      n = n + 1
      branch = name .. "-" .. n
    end
    check(git(root, "worktree", "add", "-b", branch, path))
    local window = open_tab(root, path, branch, task, args.focus == true)
    return { branch = branch, path = path, window_id = window.window_id }
  end,
}

rex.action{
  name = "open_task",
  title = "Task: Open Worktree",
  description = "Open a tab with an agent in an existing worktree",
  category = "Tasks",
  args = { path = "string" },
  run = function(_, args)
    local root = check(project_root(args.path))
    local branch = git(args.path, "branch", "--show-current")
    open_tab(root, args.path, branch ~= "" and branch or "detached", nil, true)
  end,
}

rex.action{
  name = "edit_setup",
  title = "Task: Edit Project Setup…",
  description = "Edit the script that prepares new worktrees of a project",
  category = "Tasks",
  args = { project = "string?" },
  run = function(ctx, args)
    local project = args.project or pick_project(ctx, "Setup for")
    if not project then return end
    local script = setup_script(check(project_root(project)))
    if not exists(script) then
      check(rex.exec{ "mkdir", "-p", (script:match("^(.*)/")) })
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
    check(rex.session.new_window{
      window_label = "setup",
      layout = rex.layout.block{ flavor = shell, options = { command = { "nvim", script } } },
    })
  end,
}

---Show Neovim beside the agent. Returns its block, and whether it was started.
local function show_editor(ctx, extra)
  local dir = pane_dir(ctx.block_id)
  if not dir then error("The focused pane has no running program", 0) end
  local root = git(dir, "rev-parse", "--show-toplevel") or dir

  local here
  local blocks = check(rex.session.list_blocks{}).blocks
  for _, block in ipairs(blocks) do
    if block.block_id == ctx.block_id then here = block.window_id end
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
    check(rex.session.move_block{
      block_id = hidden, anchor_block_id = ctx.block_id, direction = "horizontal", side = "before", ratio = 0.6,
    })
    rex.session.focus_block{ block_id = hidden }
    return hidden, "restored"
  end

  local command = { "nvim" }
  for _, arg in ipairs(extra or {}) do command[#command + 1] = arg end
  local split = check(rex.session.new_split{
    anchor_id = ctx.block_id, direction = "horizontal", side = "before", ratio = 0.6, focus = true,
    layout = rex.layout.block{ flavor = shell, label = "editor", options = { command = command, cwd = root } },
  })
  return split.block_ids[1], "started"
end

rex.action{
  name = "toggle_editor",
  title = "Task: Show or Hide Neovim",
  description = "Open Neovim beside the agent. Hiding it keeps it running.",
  category = "Tasks",
  run = function(ctx)
    local block, state = show_editor(ctx)
    if state ~= "visible" then return end
    -- Hiding the only pane would close the tab
    local panes = 0
    local blocks = check(rex.session.list_blocks{}).blocks
    local window
    for _, b in ipairs(blocks) do
      if b.block_id == block then window = b.window_id end
    end
    for _, b in ipairs(blocks) do
      if b.window_id == window then panes = panes + 1 end
    end
    if panes < 2 then error("Neovim is the only pane in this tab", 0) end
    check(rex.session.set_block_label{ block_id = block, label = "editor" })
    check(rex.session.detach_block{ block_id = block })
  end,
}

rex.action{
  name = "review_task",
  title = "Task: Review Changes",
  description = "Open Neovim on everything this worktree changed",
  category = "Tasks",
  run = function(ctx)
    local review = "lua require('worktree').review()"
    local block, state = show_editor(ctx, { "-c", "lua vim.schedule(function() require('worktree').review() end)" })
    if state ~= "started" then
      rex.session.focus_block{ block_id = block }
      -- Ctrl-\ Ctrl-N returns to normal mode from any mode
      check(rex.block.call(terminal, "write", { block_id = block, data = "\28\14:" .. review .. "\r" }))
    end
  end,
}

rex.bind("ctrl+s>n", "new_task")
rex.bind("ctrl+s>e", "toggle_editor")
rex.bind("ctrl+s>v", "review_task")
