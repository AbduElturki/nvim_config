-- File tree on the left. For opening files only: yazi (<leader>-) renames,
-- moves and deletes them.
local M = {}

local ns = vim.api.nvim_create_namespace("user.tree")
local group = vim.api.nvim_create_augroup("user.tree", {})

---@class tree.Item
---@field path string
---@field name string
---@field dir boolean
---@field depth integer

local buf ---@type integer?
local root ---@type string
local expanded = {} ---@type table<string, boolean>
local items = {} ---@type tree.Item[]
local status = {} ---@type table<string, string> Highlight group by path

---The tree's window in this tab.
local function window()
	return vim.iter(vim.api.nvim_tabpage_list_wins(0)):find(function(win)
		return vim.api.nvim_win_get_buf(win) == buf
	end)
end

local function scan(dir, depth)
	local found = {}
	for name, kind in vim.fs.dir(dir) do
		if name ~= ".git" and name ~= ".DS_Store" then
			local path = dir .. "/" .. name
			if kind == "link" then
				kind = (vim.uv.fs_stat(path) or {}).type
			end
			found[#found + 1] = { path = path, name = name, dir = kind == "directory", depth = depth }
		end
	end
	table.sort(found, function(a, b)
		if a.dir ~= b.dir then
			return a.dir
		end
		return a.name:lower() < b.name:lower()
	end)
	for _, item in ipairs(found) do
		items[#items + 1] = item
		if item.dir and expanded[item.path] then
			scan(item.path, depth + 1)
		end
	end
end

---The file shown in the editor, and the folders above it.
local current ---@type string?

local function draw()
	if not buf or not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	items = {}
	scan(root, 1)
	local lines = { " " .. vim.fs.basename(root) }
	local icons = {}
	for i, item in ipairs(items) do
		local icon, hl
		if item.dir then
			icon, hl = expanded[item.path] and "▾ \u{f07c}" or "▸ \u{f07b}", "Function"
		else
			icon, hl = require("icons").get(item.name)
			icon = "  " .. icon
		end
		local indent = (" "):rep(item.depth * 2 - 1)
		icons[i] = { #indent, #indent + #icon, hl }
		lines[i + 1] = indent .. icon .. " " .. item.name:gsub("\n", "?")
	end
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false

	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, { line_hl_group = "Title" })
	for i, item in ipairs(items) do
		local from, to, hl = unpack(icons[i])
		vim.api.nvim_buf_set_extmark(buf, ns, i, from, { end_col = to, hl_group = hl })
		local state = status[item.path]
		if state then
			vim.api.nvim_buf_set_extmark(buf, ns, i, to, { end_col = #lines[i + 1], hl_group = state })
		end
		if item.path == current then
			vim.api.nvim_buf_set_extmark(buf, ns, i, 0, { line_hl_group = "TreeCurrent" })
		end
	end
end

---Color changed, new and ignored files, then draw again.
local function refresh()
	if not window() then
		return
	end
	draw()
	local asked = root
	vim.system(
		{ "git", "-C", root, "status", "--porcelain", "-z", "--ignored", "--no-renames", "--", "." },
		{ text = true },
		vim.schedule_wrap(function(result)
			if result.code ~= 0 or asked ~= root then
				return
			end
			local top = vim.fs.root(root, ".git")
			local found = {}
			for code, path in result.stdout:gmatch("(..) ([^%z]+)%z") do
				path = top .. "/" .. path:gsub("/$", "")
				if code == "!!" then
					found[path] = "TreeIgnored"
				else
					local hl = (code == "??" or code:find("A")) and "TreeNew" or "TreeChanged"
					found[path] = hl
					-- Folders show that something inside them changed
					for parent in vim.fs.parents(path) do
						if #parent <= #root then
							break
						end
						found[parent] = found[parent] or "TreeChanged"
					end
				end
			end
			status = found
			draw()
		end)
	)
end

---Highlight the file in the editor and unfold the folders above it.
local function follow()
	local win = window()
	local path = vim.api.nvim_buf_get_name(0)
	if not win or vim.bo.buftype ~= "" or path == current or not vim.startswith(path, root .. "/") then
		return
	end
	current = path
	for parent in vim.fs.parents(path) do
		if #parent <= #root then
			break
		end
		expanded[parent] = true
	end
	draw()
	for i, item in ipairs(items) do
		if item.path == path then
			vim.api.nvim_win_set_cursor(win, { i + 1, 0 })
		end
	end
end

local function item_at_cursor()
	return items[vim.fn.line(".") - 1]
end

---@param split? boolean
local function open(split)
	local item = item_at_cursor()
	if not item then
		return
	elseif item.dir then
		expanded[item.path] = not expanded[item.path] or nil
		draw()
		return
	end
	local is_editor = require("bufferline").is_editor
	local previous = vim.fn.win_getid(vim.fn.winnr("#"))
	local target = previous ~= 0 and is_editor(previous) and previous
		or vim.iter(vim.api.nvim_tabpage_list_wins(0)):find(is_editor)
	if target then
		vim.api.nvim_set_current_win(target)
		vim.cmd((split and "rightbelow vsplit " or "edit ") .. vim.fn.fnameescape(item.path))
	else
		vim.cmd("rightbelow vsplit " .. vim.fn.fnameescape(item.path))
		vim.api.nvim_win_set_width(assert(window()), 32)
	end
end

---Close the folder at the cursor, or the one it is in.
local function collapse()
	local item = item_at_cursor()
	if not item then
		return
	end
	local path = item.dir and expanded[item.path] and item.path or vim.fs.dirname(item.path)
	if path == root then
		return
	end
	expanded[path] = nil
	draw()
	for i, other in ipairs(items) do
		if other.path == path then
			vim.api.nvim_win_set_cursor(0, { i + 1, 0 })
		end
	end
end

local function create()
	buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].filetype = "tree"
	local function map(lhs, rhs, desc)
		vim.keymap.set("n", lhs, rhs, { buffer = buf, nowait = true, desc = desc })
	end
	map("<CR>", open, "Open")
	map("l", open, "Open")
	map("<LeftRelease>", open, "Open")
	map("v", function()
		open(true)
	end, "Open beside")
	map("h", collapse, "Close folder")
	map("R", refresh, "Refresh")
	map("q", M.toggle, "Close tree")
end

---Open the tree and go to it, or close it.
function M.toggle()
	local win = window()
	if win then
		vim.api.nvim_win_close(win, true)
		return
	end
	local name = vim.api.nvim_buf_get_name(0)
	root = vim.fs.root(0, ".git") or vim.fn.getcwd()
	if not buf or not vim.api.nvim_buf_is_valid(buf) then
		create()
	end
	local editor = vim.api.nvim_get_current_win()
	win = vim.api.nvim_open_win(assert(buf), false, { split = "left", win = -1, width = 32 })
	for option, value in pairs({
		number = false,
		relativenumber = false,
		signcolumn = "no",
		colorcolumn = "",
		list = false,
		winfixwidth = true,
		winfixbuf = true,
		cursorline = true,
		statusline = "%#StatusLineDim# Enter open · v beside · q close",
	}) do
		vim.wo[win][0][option] = value
	end
	current = nil
	vim.api.nvim_win_call(editor, follow)
	refresh()
	if name == "" or vim.bo.buftype ~= "" or not current then
		draw()
	end
	vim.api.nvim_set_current_win(win)
end

vim.api.nvim_create_autocmd("BufEnter", { group = group, callback = vim.schedule_wrap(follow) })
vim.api.nvim_create_autocmd({ "BufWritePost", "FocusGained" }, { group = group, callback = refresh })
vim.api.nvim_create_autocmd("QuitPre", {
	group = group,
	desc = "Don't stay open with only the tree left",
	callback = function()
		local tree = window()
		local others = vim.iter(vim.api.nvim_tabpage_list_wins(0)):filter(function(win)
			return win ~= tree and vim.api.nvim_win_get_config(win).relative == ""
		end)
		if tree and vim.api.nvim_get_current_win() ~= tree and #others:totable() == 1 then
			vim.api.nvim_win_close(tree, true)
		end
	end,
})

return M
