-- "You are here" in the status line: project › dir › file › function
local M = {}

local scopes = {
	-- Python, Lua, C++
	class_definition = "name",
	function_definition = "name",
	function_declaration = "name",
	class_specifier = "name",
	struct_specifier = "name",
	namespace_definition = "name",
	-- Rust
	function_item = "name",
	struct_item = "name",
	enum_item = "name",
	trait_item = "name",
	mod_item = "name",
	impl_item = "type",
}

local function field(node, name)
	return node:field(name)[1]
end

---Names of the classes and functions around the cursor, outermost first.
local function scope_names(win, buf)
	local pos = vim.api.nvim_win_get_cursor(win)
	local ok, node = pcall(vim.treesitter.get_node, { bufnr = buf, pos = { pos[1] - 1, pos[2] } })
	local names = {}
	while ok and node do
		local key = scopes[node:type()]
		if key and field(node, "body") then
			local name = field(node, key)
			-- C++ wraps function names in declarators
			local inner = not name and field(node, "declarator")
			while inner do
				name = inner
				inner = field(inner, "declarator") or (inner:type() == "reference_declarator" and inner:named_child(0))
			end
			if name then
				table.insert(names, 1, (vim.treesitter.get_node_text(name, buf):gsub("%s+", " ")))
			end
		end
		node = node:parent()
	end
	return names
end

local function escape(s)
	return (s:gsub("%%", "%%%%"))
end

---@param win integer
---@param buf integer
---@param short? boolean Leave out the folders
function M.render(win, buf, short)
	local path = vim.b[buf].breadcrumb_path
	local parts = vim.split(short and vim.fs.basename(path) or path, "/")
	for i, part in ipairs(parts) do
		parts[i] = ("%%#%s#%s"):format(i == #parts and "CrumbFile" or "StatusLineDim", escape(part))
	end
	-- Without folders, cut the scopes before the file name
	if short then
		parts[#parts] = parts[#parts] .. "%<"
	end
	for _, name in ipairs(scope_names(win, buf)) do
		parts[#parts + 1] = "%#CrumbScope#" .. escape(name)
	end
	return (short and "" or "%<") .. table.concat(parts, "%#StatusLineDim# › ") .. "%*%m%r"
end

vim.api.nvim_create_autocmd({ "BufWinEnter", "BufFilePost" }, {
	group = vim.api.nvim_create_augroup("user.breadcrumb", {}),
	callback = function(ev)
		local name = vim.api.nvim_buf_get_name(ev.buf)
		if vim.bo[ev.buf].buftype == "" and name ~= "" and not name:find("^%a+://") then
			local root = vim.fs.root(ev.buf, ".git")
			vim.b[ev.buf].breadcrumb_path = root and vim.fs.relpath(vim.fs.dirname(root), name)
				or vim.fn.fnamemodify(name, ":~")
		end
	end,
})

return M
