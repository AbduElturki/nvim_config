-- One session per directory. Restored when nvim starts without arguments and
-- saved on exit. Uses the same files auto-session did.
local M = {}

local dir = vim.fn.stdpath("data") .. "/sessions/"
local skip = { ["/"] = true }
for _, path in ipairs({ "~", "~/Projects", "~/Downloads" }) do
	skip[vim.fn.expand(path)] = true
end

---@param path string
---@return string
local function session_file(path)
	local name = path:gsub("[^%w%-%._~]", function(c)
		return ("%%%02X"):format(c:byte())
	end)
	return dir .. name .. ".vim"
end

---Delete the session of a directory.
---@param path string
function M.forget(path)
	vim.fn.delete(session_file(path))
end

local root ---@type string? Directory this session belongs to
local group = vim.api.nvim_create_augroup("user.session", {})

vim.api.nvim_create_autocmd("StdinReadPre", {
	group = group,
	callback = function()
		vim.g.read_stdin = true
	end,
})

vim.api.nvim_create_autocmd("VimEnter", {
	group = group,
	nested = true,
	callback = function()
		local cwd = vim.fn.getcwd()
		if vim.fn.argc() > 0 or vim.g.read_stdin or skip[cwd] or #vim.api.nvim_list_uis() == 0 then
			return
		end
		root = cwd
		local file = session_file(cwd)
		if vim.fn.filereadable(file) == 1 then
			vim.cmd("silent! source " .. vim.fn.fnameescape(file))
		end
	end,
})

vim.api.nvim_create_autocmd("VimLeavePre", {
	group = group,
	callback = function()
		-- A removed git worktree has no directory left. Its session would record
		-- an empty path and later restore in the home directory.
		if not root or not vim.uv.fs_stat(root) then
			return
		end
		-- Diff views can't be restored from a session
		local diffview = package.loaded["diffview.lib"]
		for _, view in ipairs(diffview and vim.list_slice(diffview.views) or {}) do
			pcall(view.close, view)
		end
		local has_file = vim.iter(vim.api.nvim_list_bufs()):any(function(buf)
			return vim.bo[buf].buflisted and vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= ""
		end)
		if has_file then
			vim.fn.mkdir(dir, "p")
			vim.cmd("mksession! " .. vim.fn.fnameescape(session_file(root)))
		end
	end,
})

return M
