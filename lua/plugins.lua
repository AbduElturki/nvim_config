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
	gh("mfussenegger/nvim-dap"),
	gh("mfussenegger/nvim-dap-python"),
	gh("igorlfs/nvim-dap-view"),
}, { confirm = false })

require("tokyonight").setup({
	style = "night",
	-- Fira Code has no italics, so the terminal would have to fake them
	styles = { comments = { italic = false }, keywords = { italic = false } },
	on_highlights = function(hl, c)
		hl.WinSeparator = { fg = c.fg_gutter }
		hl.DiffviewDiffDeleteDim = { fg = c.fg_gutter }
		hl.ColorColumn = { bg = c.bg_highlight }
		hl.StatusLine = { fg = c.fg_sidebar, bg = c.bg_statusline }
		hl.StatusLineBranch = { fg = c.magenta, bg = c.bg_statusline }
		hl.StatusLineDim = { fg = c.dark5, bg = c.bg_statusline }
		for name, color in pairs({
			Normal = c.blue,
			Insert = c.green,
			Visual = c.magenta,
			Command = c.yellow,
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

require("diffview").setup({ use_icons = false, enhanced_diff_hl = true })

require("gitsigns").setup({
	current_line_blame = true,
	current_line_blame_formatter = "<author>, <author_time:%Y-%m-%d> - <summary>",
})

require("nvim-treesitter").install({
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
