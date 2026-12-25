local o = vim.o

-- UI
o.number = true
o.relativenumber = true
o.signcolumn = "yes"
o.cursorline = true
o.colorcolumn = "80"
o.scrolloff = 8
o.wrap = false
o.winborder = "rounded"
o.showmode = false
o.list = true
vim.opt.listchars = { tab = "  ", leadmultispace = "│ ", trail = "·", nbsp = "␣" }
o.statusline = "%!v:lua.require'statusline'.render()"

-- Indentation
o.tabstop = 2
o.shiftwidth = 2
o.shiftround = true
o.expandtab = true
o.smartindent = true

-- Search
o.ignorecase = true
o.smartcase = true

-- Files
o.swapfile = false
o.undofile = true
o.clipboard = "unnamedplus"
o.sessionoptions = "buffers,curdir,folds,tabpages,winsize"

-- Timing (updatetime drives CursorHold: diagnostics and symbol highlights)
o.updatetime = 300
o.timeoutlen = 500
o.ttimeoutlen = 10

-- Completion: LSP (omnifunc), then words from open buffers
o.autocomplete = true
o.complete = "o,.,w,b"
o.completeopt = "menuone,noselect,popup,fuzzy"
o.pumheight = 8

vim.diagnostic.config({
	severity_sort = true,
	virtual_lines = { current_line = true },
	signs = {
		text = {
			[vim.diagnostic.severity.ERROR] = "E",
			[vim.diagnostic.severity.WARN] = "W",
			[vim.diagnostic.severity.INFO] = "I",
			[vim.diagnostic.severity.HINT] = "H",
		},
	},
})
