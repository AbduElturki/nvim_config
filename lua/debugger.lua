-- Loaded by the first <leader>b* mapping.
local dap = require("dap")

dap.adapters.lldb = { type = "executable", command = "xcrun", args = { "lldb-dap" } }

dap.configurations.cpp = {
	{
		name = "Launch file",
		type = "lldb",
		request = "launch",
		program = function()
			return vim.fn.input("Path to executable: ", vim.fn.getcwd() .. "/", "file")
		end,
		cwd = "${workspaceFolder}",
		stopOnEntry = false,
	},
}
dap.configurations.c = dap.configurations.cpp
dap.configurations.rust = dap.configurations.cpp
dap.configurations.zig = dap.configurations.cpp

require("dap-python").setup("uv")
vim.fn.sign_define("DapBreakpoint", { text = "●", texthl = "DiagnosticSignError" })

return dap
