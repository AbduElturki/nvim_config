-- Umbreon: a black body with glowing yellow rings. Yellow is the one strong
-- color, the rest of the code is calm. Used as the palette of tokyonight. The
-- Rex side is in ../rex: umbreon, paint.zsh, appearance.sh and tasks.lua.
local M = {}

M.ring = "#ffd94a"

local palette = {
	bg = "#1a1d23",
	bg_dark = "#121419",
	bg_dark1 = "#0c0e11",
	bg_highlight = "#262b34",
	bg_statusline = "#121419",
	bg_sidebar = "#121419",
	bg_float = "#121419",
	bg_popup = "#121419",
	bg_visual = "#3a4256",
	bg_search = "#6b5a12",
	black = "#0c0e11",
	border = "#0c0e11",
	border_highlight = "#8a7a3a",
	fg = "#f4f7fa",
	fg_dark = "#cdd4dd",
	fg_float = "#f4f7fa",
	fg_sidebar = "#cdd4dd",
	fg_gutter = "#505a69",
	dark3 = "#8994a3",
	dark5 = "#89929f",
	comment = "#a3adbb",
	terminal_black = "#4c5666",
	blue = "#82c0ff", -- functions
	blue1 = "#a5dfe8", -- types
	blue2 = "#8accd8",
	blue5 = "#bcc6d3",
	blue6 = "#d3dbe5",
	cyan = "#a5dfe8",
	magenta = "#ffd94a", -- keywords
	magenta2 = "#ff8a8a",
	purple = "#ffe88f",
	orange = "#ffb07a", -- constants
	yellow = "#e6dcc0", -- parameters
	green = "#addb9f", -- strings
	green1 = "#c9d6e6",
	green2 = "#8fd0a0",
	teal = "#8fd3c8",
	red = "#ff8585",
	red1 = "#ff5f66",
	error = "#ff5f66",
	warning = "#ffb454",
	info = "#82c0ff",
	hint = "#8fd3c8",
}

---@param colors table<string, any> Changed in place
function M.apply(colors)
	for name, color in pairs(palette) do
		colors[name] = color
	end
	colors.diff = { add = "#1d432c", delete = "#552a30", change = "#22364a", text = "#335a7d" }
	colors.git = { add = "#8fd08a", change = "#82c0ff", delete = "#ff8585", ignore = "#8994a3" }
end

local faces = {
	n = "●▾●",
	i = "●▿●",
	v = "●_●",
	V = "●_●",
	["\22"] = "●_●",
	R = "●!●",
	c = "●?●",
	t = "●~●",
}

---Umbreon's face for a mode. It is angry while the file has errors.
---@param mode string
---@param errors? integer
function M.face(mode, errors)
	if mode == "n" and (errors or 0) > 0 then
		return "×_×"
	end
	return faces[mode] or faces.n
end

return M
