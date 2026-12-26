-- Floating terminals, one per key, that keep running while hidden.
local M = {}

---@type table<string, { buf: integer, win: integer?, job: integer }>
local terms = {}

local function open_float(buf, hint)
	local width = math.floor(vim.o.columns * 0.85)
	local height = math.floor(vim.o.lines * 0.8)
	return vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = width,
		height = height,
		col = math.floor((vim.o.columns - width) / 2),
		row = math.floor((vim.o.lines - height) / 2) - 1,
		style = "minimal",
		footer = " " .. (hint or "Esc then q hides this, i types again") .. " ",
		footer_pos = "center",
	})
end

local function visible(term)
	return term.win and vim.api.nvim_win_is_valid(term.win) and vim.api.nvim_win_get_buf(term.win) == term.buf
end

---@class terminal.Opts
---@field cmd? string[] Defaults to your shell
---@field cwd? string
---@field env? table<string, string>
---@field tui? boolean Leave <Esc> to the program instead of leaving terminal mode
---@field on_exit? fun()
---@field hint? string Keys to show below the terminal

---Show the terminal, starting it if needed.
---@param key string
---@param opts? terminal.Opts
function M.open(key, opts)
	opts = opts or {}
	local term = terms[key]
	if term and vim.api.nvim_buf_is_valid(term.buf) then
		if visible(term) then
			vim.api.nvim_set_current_win(term.win)
		else
			term.win = open_float(term.buf, opts.hint)
		end
		vim.cmd.startinsert()
		return term
	end

	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "hide"
	term = { buf = buf, win = open_float(buf, opts.hint) }
	terms[key] = term
	term.job = vim.fn.jobstart(opts.cmd or { vim.o.shell }, {
		term = true,
		cwd = opts.cwd,
		env = opts.env,
		on_exit = function()
			if terms[key] == term then
				terms[key] = nil
			end
			if vim.api.nvim_buf_is_valid(buf) then
				vim.api.nvim_buf_delete(buf, { force = true })
			end
			if opts.on_exit then
				opts.on_exit()
			end
		end,
	})
	if not opts.tui then
		vim.keymap.set("t", "<Esc>", [[<C-\><C-n>]], { buffer = buf })
		vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = buf })
	end
	vim.cmd.startinsert()
	return term
end

---@param key string
---@param opts? terminal.Opts
function M.toggle(key, opts)
	local term = terms[key]
	if term and visible(term) then
		vim.api.nvim_win_close(term.win, true)
		term.win = nil
	else
		M.open(key, opts)
	end
end

---Run a command line in the shared shell terminal.
---@param line string
function M.send(line)
	vim.fn.chansend(M.open("shell").job, line .. "\r")
end

---Pick files with yazi and open them here.
---@param path string
function M.yazi(path)
	local chosen = vim.fn.tempname()
	local vsplit = vim.fn.tempname() -- created by yazi/plugins/vsplit.yazi
	M.open("yazi", {
		cmd = { "yazi", "--chooser-file", chosen, path },
		env = { YAZI_CONFIG_HOME = vim.fn.stdpath("config") .. "/yazi", NVIM_YAZI_VSPLIT = vsplit },
		tui = true,
		hint = "Enter open · v open beside · q cancel · ~ help",
		on_exit = function()
			local open = vim.cmd.edit
			if vim.fn.delete(vsplit) == 0 then
				open = function(file)
					vim.cmd("rightbelow vsplit " .. file)
				end
			end
			if vim.fn.filereadable(chosen) == 1 then
				for _, file in ipairs(vim.fn.readfile(chosen)) do
					open(vim.fn.fnameescape(file))
				end
				vim.fn.delete(chosen)
			end
		end,
	})
end

-- Running jobs would otherwise block :q and :qa. ExitPre only fires when Neovim
-- is really about to exit, not on every closed window.
vim.api.nvim_create_autocmd("ExitPre", {
	group = vim.api.nvim_create_augroup("user.terminal", {}),
	callback = function()
		for _, term in pairs(terms) do
			vim.fn.jobstop(term.job)
			if vim.api.nvim_buf_is_valid(term.buf) then
				vim.api.nvim_buf_delete(term.buf, { force = true })
			end
		end
	end,
})

return M
