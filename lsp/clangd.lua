return {
	cmd = { "clangd", "--background-index", "-j=4", "--pch-storage=memory" },
	filetypes = { "c", "cpp" },
	root_markers = { ".clangd", "compile_commands.json", "compile_flags.txt", "CMakeLists.txt", ".git" },
}
