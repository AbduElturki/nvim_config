local M = {}

local modes = {
	n = { "NORMAL", "ModeNormal" },
	i = { "INSERT", "ModeInsert" },
	v = { "VISUAL", "ModeVisual" },
	V = { "V-LINE", "ModeVisual" },
	["\22"] = { "V-BLOCK", "ModeVisual" },
	s = { "SELECT", "ModeVisual" },
	S = { "S-LINE", "ModeVisual" },
	c = { "COMMAND", "ModeCommand" },
	R = { "REPLACE", "ModeReplace" },
	t = { "TERMINAL", "ModeTerminal" },
}

local function escape(s)
	return (s:gsub("%%", "%%%%"))
end

function M.render()
	local win = vim.g.statusline_winid
	local buf = vim.api.nvim_win_get_buf(win)
	local focused = win == vim.api.nvim_get_current_win()
	local wide = vim.api.nvim_win_get_width(win) >= 70
	local mode = modes[vim.api.nvim_get_mode().mode:sub(1, 1)] or modes.n
	local parts = { focused and ("%%#%s# %s %%*"):format(mode[2], mode[1]) or "" }

	local git = vim.b[buf].gitsigns_status_dict
	if wide and git and git.head and git.head ~= "" then
		parts[#parts + 1] = ("%%#StatusLineBranch#%s%%*"):format(escape(git.head))
		local changes = vim.b[buf].gitsigns_status
		if changes and changes ~= "" then
			parts[#parts + 1] = ("%%#StatusLineDim#%s%%*"):format(escape(changes))
		end
	end

	-- Diffview's own buffers have long internal names
	local name = vim.api.nvim_buf_get_name(buf)
	if name:find("^diffview://.*/panels/") then
		parts[#parts + 1] = "Changed files"
	elseif name:find("^diffview://") then
		parts[#parts + 1] = "%<%t (old version)"
	elseif vim.b[buf].breadcrumb_path then
		parts[#parts + 1] = require("breadcrumb").render(win, buf)
	else
		parts[#parts + 1] = "%<%f%m%r"
	end
	parts[#parts + 1] = "%="
	parts[#parts + 1] = escape(vim.ui.progress_status())
	parts[#parts + 1] = vim.diagnostic.status(buf)
	if wide and vim.bo[buf].filetype ~= "" then
		parts[#parts + 1] = "%#StatusLineDim#" .. escape(vim.bo[buf].filetype) .. "%*"
	end
	parts[#parts + 1] = ("%%#%s# %%l:%%c %%p%%%% %%*"):format(focused and mode[2] or "StatusLineDim")

	return table.concat(
		vim.tbl_filter(function(part)
			return part ~= ""
		end, parts),
		" "
	)
end

return M
