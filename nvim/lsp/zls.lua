-- zls has to match the installed Zig version, so it is not taken from Homebrew.
local mason = vim.fn.stdpath("data") .. "/mason/bin/zls"

return {
	cmd = { vim.fn.executable("zls") == 1 and "zls" or mason },
	filetypes = { "zig", "zir" },
	root_markers = { "zls.json", "build.zig", ".git" },
}
