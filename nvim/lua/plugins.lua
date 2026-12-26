-- Managed by the built-in vim.pack. Update with :packupdate, remove with :packdel.
local function gh(repo)
	return "https://github.com/" .. repo
end

-- Parsers must match the nvim-treesitter revision. Defined before add() so it
-- also sees changes made during startup.
vim.api.nvim_create_autocmd("PackChanged", {
	callback = function(ev)
		if ev.data.spec.name == "nvim-treesitter" and ev.data.kind == "update" then
			if not ev.data.active then
				vim.cmd.packadd("nvim-treesitter")
			end
			vim.cmd("TSUpdate")
		end
	end,
})

vim.pack.add({
	gh("folke/tokyonight.nvim"),
	gh("folke/which-key.nvim"),
	gh("ibhagwan/fzf-lua"),
	gh("lewis6991/gitsigns.nvim"),
	gh("sindrets/diffview.nvim"),
	{ src = gh("nvim-treesitter/nvim-treesitter"), version = "main" },
	gh("stevearc/conform.nvim"),
	gh("nvim-mini/mini.map"),
	gh("mfussenegger/nvim-dap"),
	gh("mfussenegger/nvim-dap-python"),
	gh("igorlfs/nvim-dap-view"),
}, { confirm = false })

require("tokyonight").setup({
	style = "night",
	-- Fira Code has no italics, so the terminal would have to fake them
	styles = { comments = { italic = false }, keywords = { italic = false } },
	on_colors = require("umbreon").apply,
	on_highlights = function(hl, c)
		local ring = require("umbreon").ring
		hl.WinSeparator = { fg = c.fg_gutter }
		hl.DiffviewDiffDeleteDim = { fg = c.fg_gutter }
		hl.ColorColumn = { bg = c.bg_highlight }
		hl.StatusLine = { fg = c.fg_sidebar, bg = c.bg_statusline }
		hl.StatusLineBranch = { fg = c.blue, bg = c.bg_statusline }
		hl.TabLine = { fg = c.fg_dark, bg = c.bg_statusline }
		hl.MiniMapNormal = { fg = c.fg_gutter, bg = c.bg }
		hl.CrumbFile = { fg = c.fg, bg = c.bg_statusline, bold = true }
		hl.TabLineFill = { bg = c.bg_statusline }
		hl.GitSignsCurrentLineBlame = { fg = c.dark3 }
		hl["@markup.raw.markdown_inline"] = { fg = c.blue }
		for level = 1, 6 do
			hl["@markup.heading." .. level .. ".markdown"] = { fg = ring, bold = true }
		end
		hl.Folded = { fg = c.dark3, bg = c.bg_statusline }
		hl.ReviewAdded = { fg = c.green }
		-- Diffview turns DiffDelete into its dim filler in these windows
		hl.ReviewOld = { fg = c.fg_dark, bg = c.diff.delete }
		hl.ReviewRemoved = { fg = c.red }
		hl.ReviewBorder = { fg = c.blue }
		hl.TreeCurrent = { bg = c.bg_highlight, bold = true }
		hl.TreeChanged = { fg = c.yellow }
		hl.TreeNew = { fg = c.green }
		hl.TreeIgnored = { fg = c.dark3 }
		hl.CrumbScope = { fg = c.blue, bg = c.bg_statusline }
		hl.WinBar = { bg = c.bg_statusline }
		hl.WinBarNC = { bg = c.bg_statusline }
		-- The focused file, the file shown in another split, and the rest
		hl.TabActive = { fg = c.fg, bg = c.bg, bold = true }
		hl.TabActiveEdge = { fg = ring, bg = c.bg }
		hl.TabVisible = { fg = c.fg_dark, bg = c.bg }
		hl.TabVisibleEdge = { fg = c.fg_gutter, bg = c.bg }
		hl.TabInactive = { fg = c.dark5, bg = c.bg_statusline }
		hl.TabInactiveEdge = { fg = c.bg_statusline, bg = c.bg_statusline }
		hl.StatusLineDim = { fg = c.dark5, bg = c.bg_statusline }
		for name, color in pairs({
			Normal = ring,
			Insert = c.green,
			Visual = c.blue1,
			Command = c.orange,
			Replace = c.red,
			Terminal = c.teal,
		}) do
			hl["Mode" .. name] = { fg = c.black, bg = color, bold = true }
		end
	end,
})
vim.cmd.colorscheme("tokyonight")

require("which-key").setup({
	icons = { mappings = false },
	spec = {
		{ "<leader>b", group = "debug" },
		{ "<leader>c", group = "code, cmake" },
		{ "<leader>f", group = "find, format" },
		{ "<leader>g", group = "git" },
		{ "<leader>r", group = "run, rename, send" },
		{ "<leader>t", group = "terminals" },
		{ "<leader>w", group = "worktrees" },
	},
})

local map = require("mini.map")
map.setup({
	integrations = {
		map.gen_integration.builtin_search(),
		map.gen_integration.diagnostic(),
		map.gen_integration.gitsigns(),
	},
	symbols = { encode = map.gen_encode_symbols.dot("4x2") },
	window = { width = 9, show_integration_count = false },
})
-- It floats over the text, so by default only show it with one wide window.
-- <leader>m sets vim.g.minimap to always (true) or never (false).
vim.api.nvim_create_autocmd({ "VimEnter", "VimResized", "WinEnter", "WinClosed", "TabEnter" }, {
	callback = vim.schedule_wrap(function()
		local wanted = vim.g.minimap
		if wanted == nil then
			local editors = vim.tbl_filter(require("bufferline").is_editor, vim.api.nvim_tabpage_list_wins(0))
			wanted = vim.o.columns >= 110 and #editors == 1
		end
		local shown = map.current.win_data[vim.api.nvim_get_current_tabpage()] ~= nil
		if wanted and not shown and not vim.t.review then
			map.open()
		elseif shown and (not wanted or vim.t.review) then
			map.close()
		end
	end),
})

require("diffview").setup({
	show_help_hints = false,
	file_panel = {
		win_config = function()
			return { position = "left", width = math.max(30, math.min(40, math.floor(vim.o.columns * 0.22))) }
		end,
	},
	enhanced_diff_hl = true,
	hooks = {
		diff_buf_win_enter = function(_, win, ctx)
			require("pr").on_window(win, ctx.layout_name)
		end,
	},
})

require("gitsigns").setup({
	current_line_blame = true,
	current_line_blame_formatter = "<author>, <author_time:%R>",
	current_line_blame_opts = { delay = 1500 },
})

local parsers = require("nvim-treesitter").install({
	"bash",
	"c",
	"cmake",
	"comment",
	"cpp",
	"javascript",
	"json",
	"lua",
	"markdown",
	"markdown_inline",
	"python",
	"query",
	"rust",
	"toml",
	"vim",
	"vimdoc",
	"yaml",
	"zig",
})
-- ../../setup.sh quits Neovim right after this
if vim.env.NVIM_SETUP then
	parsers:wait(300000)
end

require("conform").setup({
	formatters_by_ft = {
		lua = { "stylua" },
		python = { "ruff_organize_imports", "ruff_format" },
		rust = { "rustfmt" },
		javascript = { "prettier" },
		cpp = { "clang-format" },
		c = { "clang-format" },
	},
	formatters = {
		-- A project's .clang-format wins; otherwise use Google style.
		["clang-format"] = { prepend_args = { "--style=file", "--fallback-style=Google" } },
	},
})

-- Use fzf for code actions and other pickers, loading it on first use.
---@diagnostic disable-next-line: duplicate-set-field
vim.ui.select = function(...)
	require("fzf-lua").register_ui_select()
	vim.ui.select(...)
end
