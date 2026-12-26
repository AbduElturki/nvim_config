local function map(lhs, rhs, desc, mode)
	vim.keymap.set(mode or "n", lhs, rhs, { desc = desc })
end

---Call a function from a module that is only loaded when the key is pressed.
local function lazy(module, fn, ...)
	local args = { ... }
	return function()
		require(module)[fn](unpack(args))
	end
end

-- Shell commands run in a Rex pane when there is one, else a floating terminal
local in_rex = vim.env.REX_BLOCK ~= nil and vim.fn.executable("rex") == 1
local function run(line)
	if in_rex then
		require("rex").run(line)
	else
		require("terminal").send(line)
	end
end

-- Completion: <CR> accepts the selected item, otherwise it is a plain newline
vim.keymap.set("i", "<CR>", function()
	return vim.fn.complete_info({ "selected" }).selected ~= -1 and "<C-y>" or "<CR>"
end, { expr = true, desc = "Accept completion" })

-- Buffers
map("<Tab>", lazy("bufferline", "cycle", 1), "Next file in this split")
map("<S-Tab>", lazy("bufferline", "cycle", -1), "Previous file in this split")
map("<leader>q", lazy("bufferline", "close"), "Close file")
map("<leader>oq", function()
	local current = vim.api.nvim_get_current_buf()
	vim.cmd("silent only")
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if buf ~= current and vim.bo[buf].buflisted and not vim.bo[buf].modified then
			vim.api.nvim_buf_delete(buf, {})
		end
	end
end, "Close all other buffers")
map("<leader>cp", function()
	local path = vim.api.nvim_buf_get_name(0)
	local root = vim.fs.root(0, ".git")
	path = root and vim.fs.relpath(root, path) or path
	vim.fn.setreg("+", path)
	vim.notify("Copied: " .. path)
end, "Copy file path (relative to git root)")

-- Find
map("<leader>ff", lazy("fzf-lua", "files"), "Find files")
map("<leader>fg", lazy("fzf-lua", "live_grep"), "Live grep")
map("<leader>fb", lazy("fzf-lua", "buffers"), "Find buffers")
map("<leader>fs", lazy("fzf-lua", "lsp_live_workspace_symbols", { symbol_style = 3 }), "Find symbols in project")
map("<leader>fk", lazy("fzf-lua", "keymaps"), "Find keymaps")
map("<leader><leader>", lazy("fzf-lua", "resume"), "Resume last search")

-- Files
map("<leader>e", lazy("tree", "toggle"), "File tree")
map("<leader>-", function()
	local file = vim.api.nvim_buf_get_name(0)
	require("terminal").yazi(vim.uv.fs_stat(file) and file or vim.fn.getcwd())
end, "Yazi at current file")
map("<C-n>", function()
	require("terminal").yazi(vim.fn.getcwd())
end, "Yazi in working directory")

-- Git
map(
	"<leader>gg",
	lazy("terminal", "toggle", "lazygit", { cmd = { "lazygit" }, tui = true, hint = "q quit · ? keys" }),
	"Lazygit"
)
map("<leader>gs", lazy("fzf-lua", "git_status"), "Git status")
map("<leader>gc", lazy("fzf-lua", "git_commits"), "Git commits")
map("<leader>gd", lazy("pr", "open"), "Diff view")
vim.keymap.set("n", "]c", function()
	return vim.t.review and not vim.wo.diff and "<Cmd>lua require('unified').go(1)<CR>" or "]c"
end, { expr = true, desc = "Next change" })
vim.keymap.set("n", "[c", function()
	return vim.t.review and not vim.wo.diff and "<Cmd>lua require('unified').go(-1)<CR>" or "[c"
end, { expr = true, desc = "Previous change" })

-- LSP. Built in: grn rename, gra code action, gri implementation, K hover
map("gd", lazy("fzf-lua", "lsp_definitions"), "Go to definition")
map("gD", vim.lsp.buf.declaration, "Go to declaration")
map("gi", vim.lsp.buf.implementation, "Go to implementation")
map("grr", lazy("fzf-lua", "lsp_references"), "Find references")
map("<leader>rn", vim.lsp.buf.rename, "Rename")
map("<leader>ca", vim.lsp.buf.code_action, "Code action", { "n", "x" })
map("<leader>ih", function()
	vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
end, "Toggle inlay hints")
map("<leader>fm", function()
	require("conform").format({ async = true, lsp_format = "fallback" })
end, "Format file")

-- Terminals
map("<leader>m", function()
	local map = require("mini.map")
	map.toggle()
	vim.g.minimap = map.current.win_data[vim.api.nvim_get_current_tabpage()] ~= nil
end, "Toggle minimap")
map("<leader>tt", lazy("terminal", "toggle", "shell"), "Toggle terminal")
map("<leader>tn", lazy("terminal", "toggle", "node", { cmd = { "node" } }), "Toggle Node")
map("<leader>tp", lazy("terminal", "toggle", "python", { cmd = { "python3" } }), "Toggle Python")

-- Run and build
map("<leader>rp", function()
	run("uv run " .. vim.fn.shellescape(vim.api.nvim_buf_get_name(0)))
end, "Run file with uv")
map("<leader>cg", function()
	run("cmake -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=1")
end, "CMake: configure")
map("<leader>cb", "<Cmd>make<CR><Cmd>cwindow<CR>", "Build")
map("<leader>ct", function()
	run("ctest --test-dir build --output-on-failure")
end, "CMake: test")

-- Debug
map("<leader>bb", lazy("debugger", "toggle_breakpoint"), "Toggle breakpoint")
map("<leader>bc", lazy("debugger", "continue"), "Start or continue")
map("<leader>bs", lazy("debugger", "step_over"), "Step over")
map("<leader>bi", lazy("debugger", "step_into"), "Step into")
map("<leader>bo", lazy("debugger", "step_out"), "Step out")
map("<leader>bl", lazy("debugger", "run_last"), "Run last")
map("<leader>bv", lazy("dap-view", "toggle"), "Toggle debug view")

-- Rex
if in_rex then
	map("<C-h>", lazy("rex", "move", "h", "left"), "Split or pane left")
	map("<C-j>", lazy("rex", "move", "j", "down"), "Split or pane below")
	map("<C-k>", lazy("rex", "move", "k", "up"), "Split or pane above")
	-- <C-l> normally clears highlights and extra cursors, so <Esc> takes that over
	map("<Esc>", vim.fn.maparg("<C-l>", "n"), "Clear highlights and cursors")
	map("<C-l>", lazy("rex", "move", "l", "right"), "Split or pane right")

	map("<leader>rs", lazy("rex", "send"), "Send line or selection to pane", { "n", "x" })
	map("<leader>rr", lazy("rex", "send", true), "Send line or selection and press Enter", { "n", "x" })
	map("<leader>rf", lazy("rex", "send_reference"), "Send file reference to pane", { "n", "x" })
	map("<leader>rc", lazy("review", "comment"), "Comment on line or selection", { "n", "x" })
	map("<leader>ra", lazy("review", "submit"), "Send all comments to the agent")
	map("<leader>rl", lazy("review", "list"), "List comments")
	map("]r", lazy("review", "go", 1), "Next comment")
	map("[r", lazy("review", "go", -1), "Previous comment")
	map("<leader>rv", lazy("pr", "toggle_viewed"), "Mark file as viewed")
	map("<leader>ru", lazy("pr", "toggle_layout"), "Review in one or two columns")
	map("<leader>rt", lazy("rex", "reset_target"), "Choose another pane to send to")

	map("<leader>wn", lazy("worktree", "new"), "New worktree with agent")
	map("<leader>ww", lazy("worktree", "switch"), "Switch worktree")
	map("<leader>wr", lazy("worktree", "review"), "Review changes in this worktree")
	map("<leader>wd", lazy("worktree", "remove"), "Remove worktree")
end
