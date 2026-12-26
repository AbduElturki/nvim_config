local M = {}

function M.text()
	local count = vim.v.foldend - vim.v.foldstart + 1
	local review = vim.wo.diff or vim.t.review
	return ("  ⋯ %d %slines"):format(count, review and "unchanged " or "")
end

return M
