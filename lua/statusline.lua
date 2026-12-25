local M = {}

local modes = {
	n = { "NORMAL", "Function" },
	i = { "INSERT", "String" },
	v = { "VISUAL", "Statement" },
	V = { "V-LINE", "Statement" },
	["\22"] = { "V-BLOCK", "Statement" },
	s = { "SELECT", "Statement" },
	S = { "S-LINE", "Statement" },
	c = { "COMMAND", "Constant" },
	R = { "REPLACE", "DiagnosticError" },
	t = { "TERMINAL", "String" },
}

local function escape(s)
	return (s:gsub("%%", "%%%%"))
end

function M.render()
	local win = vim.g.statusline_winid
	local buf = vim.api.nvim_win_get_buf(win)
	if win ~= vim.api.nvim_get_current_win() then
		return " %f%m %= %l:%c "
	end

	local mode = modes[vim.api.nvim_get_mode().mode:sub(1, 1)] or modes.n
	local parts = { ("%%#%s# %s %%*"):format(mode[2], mode[1]) }

	local git = vim.b[buf].gitsigns_status_dict
	if git and git.head and git.head ~= "" then
		parts[#parts + 1] = escape(git.head)
		local changes = vim.b[buf].gitsigns_status
		if changes and changes ~= "" then
			parts[#parts + 1] = escape(changes)
		end
	end

	parts[#parts + 1] = "%<%f%m%r"
	parts[#parts + 1] = "%="
	parts[#parts + 1] = escape(vim.ui.progress_status())
	parts[#parts + 1] = vim.diagnostic.status(buf)
	parts[#parts + 1] = "%y %p%% %l:%c "

	return table.concat(
		vim.tbl_filter(function(part)
			return part ~= ""
		end, parts),
		" "
	)
end

return M
