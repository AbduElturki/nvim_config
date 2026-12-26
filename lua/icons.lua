-- File type icons (Nerd Font) and the highlight group each takes its color from
local M = {}

local by_name = {
	["CMakeLists.txt"] = { "\u{e615}", "Function" },
	["Dockerfile"] = { "\u{f308}", "Function" },
	["Makefile"] = { "\u{e615}", "Comment" },
	[".gitignore"] = { "\u{f1d3}", "Constant" },
}

local by_extension = {
	c = { "\u{e61e}", "Function" },
	cpp = { "\u{e61d}", "Function" },
	h = { "\u{f0fd}", "Statement" },
	hpp = { "\u{f0fd}", "Statement" },
	cmake = { "\u{e615}", "Function" },
	css = { "\u{e749}", "Function" },
	html = { "\u{e736}", "Constant" },
	js = { "\u{e74e}", "DiagnosticWarn" },
	json = { "\u{e60b}", "DiagnosticWarn" },
	lock = { "\u{f023}", "Comment" },
	lua = { "\u{e620}", "Function" },
	md = { "\u{f48a}", "Special" },
	py = { "\u{e73c}", "DiagnosticWarn" },
	rs = { "\u{e7a8}", "Constant" },
	sh = { "\u{f489}", "String" },
	toml = { "\u{e615}", "Comment" },
	ts = { "\u{e628}", "Function" },
	txt = { "\u{f15c}", "Comment" },
	yaml = { "\u{e615}", "Statement" },
	yml = { "\u{e615}", "Statement" },
	zig = { "\u{e6a9}", "Constant" },
}
by_extension.cc = by_extension.cpp
by_extension.cxx = by_extension.cpp

---@param name string File name without directory
---@return string icon, string highlight
function M.get(name)
	local found = by_name[name] or by_extension[name:match("%.(%w+)$")] or { "\u{f15b}", "Comment" }
	return found[1], found[2]
end

return M
