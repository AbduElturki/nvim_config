-- Integration with the Rex terminal. Only loaded inside a Rex pane.
local M = {}

local self_pane = vim.env.REX_BLOCK
local shells = { bash = true, fish = true, sh = true, zsh = true }

local where = { left = "to the left", right = "to the right", up = "above", down = "below" }

local run_pane ---@type string? Pane that commands run in
local target ---@type string? Pane that text is sent to

---Run a rex command. Returns its output, or nil after reporting an error.
---@param args string[]
---@param opts? { stdin?: string, quiet?: boolean }
local function rex(args, opts)
	opts = opts or {}
	local cmd = vim.list_extend({ "rex" }, args)
	local out = vim.system(cmd, { text = true, stdin = opts.stdin }):wait(5000)
	if out.code == 0 then
		return out.stdout
	end
	if not opts.quiet then
		vim.notify("rex: " .. vim.trim(out.stderr or "failed"), vim.log.levels.ERROR)
	end
end

---The program in the foreground of a pane, or nil if the pane is gone or idle.
---@param pane string
---@return { name: string, argv0?: string, cwd: string }?
local function foreground(pane)
	local out = rex({ "block", "call", "-b", pane, "process" }, { quiet = true })
	local process = out and vim.json.decode(out, { luanil = { object = true } })
	return process and process.foreground
end

---A readable program name: Claude Code's binary, for one, is named after its version.
local function program(process)
	return (vim.fs.basename(process.argv0 or process.name):gsub("^%-", ""))
end

---Move to the next split, or to the next Rex pane at the edge.
---@param key "h"|"j"|"k"|"l"
---@param direction "left"|"down"|"up"|"right"
function M.move(key, direction)
	if vim.fn.winnr() ~= vim.fn.winnr(key) then
		vim.cmd.wincmd(key)
	else
		-- Rex stops silently at the edge of a tab, so say when nothing moved
		vim.system({ "rex", "focus", direction, "-s", self_pane }, {}, function()
			vim.system({ "rex", "session", "inspect", self_pane, "--json" }, { text = true }, function(out)
				if out.code ~= 0 then
					return
				end
				for _, window in ipairs(vim.json.decode(out.stdout).windows) do
					if window.focused_block_id == self_pane then
						vim.schedule(function()
							vim.notify("rex: no pane " .. where[direction] .. " in this tab")
						end)
					end
				end
			end)
		end)
	end
end

---Type text into a pane. Uses a bracketed paste where the program supports it,
---so that several lines arrive as one block.
---@param pane string
---@param text string
---@param enter? boolean
local function send(pane, text, enter)
	local modes = rex({ "block", "call", "-b", pane, "modes" })
	if not modes then
		return false
	end
	text = text:gsub("\27", "")
	for _, mode in ipairs(vim.json.decode(modes).modes) do
		if mode.name == "bracketed_paste" and mode.set then
			text = "\27[200~" .. text .. "\27[201~"
		end
	end
	if not rex({ "send", "-b", pane }, { stdin = text }) then
		return false
	end
	return not enter or rex({ "send-key", "-b", pane, "enter" }) ~= nil
end

---The shell pane that a task's tab comes with.
local function idle_shell()
	local panes, window = M.panes(), nil
	for _, pane in ipairs(panes) do
		window = pane.id == self_pane and pane.window or window
	end
	for _, pane in ipairs(panes) do
		if pane.window == window and pane.label == "shell" and shells[pane.process.name] then
			return pane.id
		end
	end
end

---Run a command line in the tab's shell, or in a new pane below the editor.
---@param line string
function M.run(line)
	if not (run_pane and foreground(run_pane)) then
		run_pane = idle_shell()
	end
	local cwd = vim.fn.getcwd()
	local process = run_pane and foreground(run_pane)
	if process and not shells[process.name] then
		vim.notify("rex: " .. process.name .. " is still running in the run pane", vim.log.levels.WARN)
		return
	end
	if not process then
		local out = rex({
			"split",
			"-b",
			self_pane,
			"--split=below",
			"--ratio=30",
			"--focus=false",
			"--label=run",
			"-c",
			cwd,
			"--json",
		})
		if not out then
			return
		end
		run_pane = vim.json.decode(out).block_ids[1]
	elseif process.cwd ~= vim.uv.fs_realpath(cwd) then
		line = "cd " .. vim.fn.shellescape(cwd) .. " && " .. line
	end
	send(assert(run_pane), line, true)
end

---@class rex.Pane
---@field id string
---@field label string
---@field window? string Nil when hidden
---@field session { session_id: string, label: string }? Only when all sessions were asked for
---@field process { name: string, argv0?: string, cwd: string }

---Run several rex commands at once. Returns the JSON each printed, or false.
---@param commands string[][]
local function query(commands)
	local running = vim.tbl_map(function(args)
		return vim.system(vim.list_extend({ "rex" }, args), { text = true })
	end, commands)
	return vim.tbl_map(function(process)
		local out = process:wait(5000)
		return out.code == 0 and vim.json.decode(out.stdout, { luanil = { object = true } })
	end, running)
end

---Every terminal pane that has a program running, in this session or in all.
---@param all? boolean
---@return rex.Pane[]
function M.panes(all)
	local sessions = { false }
	if all then
		local out = rex({ "ls", "--json" })
		sessions = out and vim.json.decode(out).sessions or {}
	end
	local panes, calls = {}, {}
	local lists = query(vim.tbl_map(function(session)
		return { "block", "ls", "-s", session and session.session_id or self_pane, "--json" }
	end, sessions))
	for i, session in ipairs(sessions) do
		for _, block in ipairs(lists[i] and lists[i].blocks or {}) do
			panes[#panes + 1] =
				{ id = block.block_id, label = block.label, window = block.window_id, session = session or nil }
			calls[#calls + 1] =
				{ "block", "call", "-s", session and session.session_id or self_pane, "-b", block.block_id, "process" }
		end
	end
	for i, result in ipairs(query(calls)) do
		panes[i].process = result and result.foreground
	end
	return vim.tbl_filter(function(pane)
		return pane.process and pane.process.cwd
	end, panes)
end

---The session this Neovim is in.
---@return string?
function M.session_id()
	local out = rex({ "whoami", "--json" })
	return out and vim.json.decode(out).session_id
end

---What a pane's agent reports about itself, such as "working".
---@param pane string
---@param session? string Needed when it isn't this one
---@return string?
function M.agent_state(pane, session)
	local out = rex({ "block", "call", "-s", session or self_pane, "-b", pane, "program_status" }, { quiet = true })
	local record = out and (vim.json.decode(out).records or {})[1]
	return record and record.state
end

M.call = rex

---Run a custom action from the Rex config. Returns its result as JSON.
---@param name string
---@param args table<string, string>
function M.action(name, args)
	return rex({ "do", name, "-s", self_pane, "--args", vim.json.encode(args), "--json" })
end

---Call back with the pane to send to, asking when there is a choice.
---@param callback fun(pane: string, process: { name: string, argv0?: string, cwd: string })
local function with_target(callback)
	local current = target and foreground(target)
	if target and current then
		return callback(target, current)
	end
	-- The other panes in this tab, such as this worktree's agent, come first
	local panes, same_tab = {}, {}
	local own_window
	for _, pane in ipairs(M.panes()) do
		if pane.id == self_pane then
			own_window = pane.window
		else
			panes[#panes + 1] = pane
		end
	end
	for _, pane in ipairs(panes) do
		if pane.window == own_window then
			same_tab[#same_tab + 1] = pane
		end
	end
	panes = #same_tab > 0 and same_tab or panes
	local function choose(pane)
		if pane then
			target = pane.id
			callback(pane.id, pane.process)
		end
	end
	if #panes == 0 then
		vim.notify("rex: no other pane in this session", vim.log.levels.WARN)
	elseif #panes == 1 then
		choose(panes[1])
	else
		vim.ui.select(panes, {
			prompt = "Send to pane",
			format_item = function(pane)
				return ("%s (%s, %s)"):format(
					pane.label,
					program(pane.process),
					vim.fn.fnamemodify(pane.process.cwd, ":~")
				)
			end,
		}, choose)
	end
end

local function visual_mode()
	local mode = vim.fn.mode()
	return mode:find("^[vV\22]") and mode or nil
end

---Send the selection, or the current line.
---@param enter? boolean Press Enter afterwards
function M.send(enter)
	local mode = visual_mode()
	local lines = mode and vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
		or { vim.api.nvim_get_current_line() }
	with_target(function(pane, process)
		if send(pane, table.concat(lines, "\n"), enter) then
			vim.notify(("rex: sent %d line(s) to %s"):format(#lines, program(process)))
		end
	end)
end

---Send a reference such as `@src/main.rs#L3-9` for a coding agent.
function M.send_reference()
	local path = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0))
	if not path then
		vim.notify("rex: this buffer has no file", vim.log.levels.WARN)
		return
	end
	local range = ""
	if visual_mode() then
		local first, last = vim.fn.line("v"), vim.fn.line(".")
		range = ("#L%d-%d"):format(math.min(first, last), math.max(first, last))
	end
	with_target(function(pane, process)
		local reference = "@" .. (vim.fs.relpath(process.cwd, path) or path) .. range
		if send(pane, reference .. " ") then
			vim.notify("rex: sent file reference to " .. program(process))
		end
	end)
end

---Send a message to the coding agent in this tab, or to a pane you choose if
---there isn't exactly one.
---@param format fun(cwd: string): string Builds the message for the agent's directory
---@param on_sent fun()
function M.send_to_agent(format, on_sent)
	local agents, own_window = {}, nil
	local panes = M.panes()
	for _, pane in ipairs(panes) do
		own_window = pane.id == self_pane and pane.window or own_window
	end
	for _, pane in ipairs(panes) do
		if pane.id ~= self_pane and pane.window == own_window then
			if pane.label == "agent" or M.agent_state(pane.id) then
				agents[#agents + 1] = pane
			end
		end
	end

	local function deliver(pane, process)
		local state = M.agent_state(pane)
		-- Enter could answer a permission prompt
		if state == "blocked" then
			vim.notify("rex: the agent is waiting for an answer, reply to it first", vim.log.levels.WARN)
			return
		end
		-- Without a reported state it may be showing a dialog, so leave Enter to you
		if send(pane, format(process.cwd), state ~= nil) then
			on_sent()
			vim.notify(state and "rex: sent to the agent" or "rex: pasted, press Enter in the agent's pane")
		end
	end
	if #agents == 1 then
		deliver(agents[1].id, agents[1].process)
	else
		with_target(deliver)
	end
end

---Forget the chosen pane and ask again on the next send.
function M.reset_target()
	target = nil
	vim.notify("rex: will ask for a pane on the next send")
end

return M
