-- Server definitions live in ../lsp/<name>.lua
vim.lsp.enable({ "clangd", "emmylua_ls", "pyright", "rust_analyzer", "zls" })

local group = vim.api.nvim_create_augroup("user.lsp", {})

vim.api.nvim_create_autocmd("LspAttach", {
	group = group,
	callback = function(ev)
		local client = assert(vim.lsp.get_client_by_id(ev.data.client_id))
		local buf = ev.buf

		if client:supports_method("textDocument/completion") then
			vim.lsp.completion.enable(true, client.id, buf, { autotrigger = true })
		end

		if client:supports_method("textDocument/inlayHint") then
			vim.lsp.inlay_hint.enable(true, { bufnr = buf })
		end

		if client:supports_method("textDocument/documentHighlight") then
			vim.api.nvim_clear_autocmds({ group = group, buffer = buf })
			vim.api.nvim_create_autocmd("CursorHold", {
				group = group,
				buffer = buf,
				callback = vim.lsp.buf.document_highlight,
			})
			vim.api.nvim_create_autocmd({ "CursorMoved", "InsertEnter" }, {
				group = group,
				buffer = buf,
				callback = vim.lsp.buf.clear_references,
			})
		end
	end,
})
