-- Review mode: Diffview with "viewed" marks and a bar of hints, like the
-- "Files changed" tab of a pull request. Comments are in review.lua.
local M = {}

local dir = vim.fn.stdpath("state") .. "/review/"
local ns = vim.api.nvim_create_namespace("user.pr")

---Hashes of files as they were when marked, by worktree and then by path.
local viewed = {} ---@type table<string, table<string, string>>
local cache = {} ---@type table<string, { stamp: string, hash: string }>

---The review in the current tab.
local function current_view()
	local lib = package.loaded["diffview.lib"]
	local view = lib and lib.get_current_view()
	-- File history views have no file panel with changes
	return view and view.panel and view.files and view.panel.ordered_file_list and view or nil
end

-- Icons in the file list
local hl = require("diffview.hl")
hl.get_file_icon = function(name)
	local icon, group = require("icons").get(name)
	return icon .. " ", group
end

-- The numbers of added and removed lines are drawn below instead, in color
local render = require("diffview.scene.views.diff.render")
package.loaded["diffview.scene.views.diff.render"] = function(panel)
	local stats = {}
	for _, file in panel.files:iter() do
		if file.kind ~= "conflicting" then
			stats[file], file.stats = file.stats, nil
		end
	end
	local ok, err = pcall(render, panel)
	for file, value in pairs(stats) do
		file.stats = value
	end
	assert(ok, err)
end

local function state_file(toplevel)
	return dir .. vim.fn.sha256(toplevel) .. ".json"
end

local function marks(toplevel)
	if not viewed[toplevel] then
		local ok, data = pcall(function()
			return vim.json.decode(table.concat(vim.fn.readfile(state_file(toplevel)), "\n"))
		end)
		viewed[toplevel] = ok and data or {}
	end
	return viewed[toplevel]
end

---Hash of a file's content, reread only when the file has been touched.
local function hash(path)
	local stat = vim.uv.fs_stat(path)
	if not stat then
		return "deleted"
	end
	local stamp = ("%d.%d.%d"):format(stat.mtime.sec, stat.mtime.nsec, stat.size)
	if not cache[path] or cache[path].stamp ~= stamp then
		local file = io.open(path, "rb")
		local content = file and file:read("*a") or ""
		if file then
			file:close()
		end
		cache[path] = { stamp = stamp, hash = vim.fn.sha256(content) }
	end
	return cache[path].hash
end

---@return "viewed"|"changed"|nil
local function status(toplevel, path)
	local mark = marks(toplevel)[path]
	return mark and (mark == hash(vim.fs.joinpath(toplevel, path)) and "viewed" or "changed") or nil
end

---Mark the current file as viewed and go to the next one that isn't. On a file
---that is already viewed, remove the mark.
function M.toggle_viewed()
	local view = current_view()
	if not view then
		vim.notify("review: open a review first (<Space>wr)")
		return
	end
	local entry = view.cur_entry
	if view.panel:is_focused() then
		entry = view.panel:get_item_at_cursor()
	end
	-- Folders in the file list have no layout
	if not entry or not entry.layout then
		return
	end
	local toplevel = view.adapter.ctx.toplevel
	local files = marks(toplevel)
	local done = status(toplevel, entry.path) == "viewed"
	files[entry.path] = not done and hash(vim.fs.joinpath(toplevel, entry.path)) or nil
	vim.fn.mkdir(dir, "p")
	vim.fn.writefile({ vim.json.encode(next(files) and files or vim.empty_dict()) }, state_file(toplevel))
	vim.cmd("redraw! | redrawtabline")
	if done then
		return
	end

	local list = view.panel:ordered_file_list()
	local start = 1
	for i, file in ipairs(list) do
		if file == entry then
			start = i
		end
	end
	for offset = 1, #list - 1 do
		local file = list[(start + offset - 1) % #list + 1]
		if status(toplevel, file.path) ~= "viewed" then
			view:set_file(file, false, true)
			return
		end
	end
	vim.notify("review: every file is viewed")
end

---Forget the marks of a removed worktree.
---@param toplevel string
function M.forget(toplevel)
	viewed[toplevel] = nil
	vim.fn.delete(state_file(toplevel))
end

-- Shown in this order. In a narrow window the highest numbers are dropped first.
local hints = {
	{ "Tab", "file", 2 },
	{ "]c", "change", 5 },
	{ "␣rv", "viewed", 3 },
	{ "␣rc", "comment", 1 },
	{ "␣rl", "list", 6 },
	{ "␣ra", "send", 4 },
	{ "␣ru", "layout", 7 },
	{ "g?", "keys", 8 },
}

---The hints that fit in a number of columns.
local function fitting_hints(columns)
	for lowest = #hints, 1, -1 do
		local parts, width = {}, 0
		for _, hint in ipairs(hints) do
			if hint[3] <= lowest then
				parts[#parts + 1] = ("%%#Special#%s%%#TabLineFill# %s  "):format(hint[1], hint[2])
				width = width + vim.fn.strdisplaywidth(hint[1] .. hint[2]) + 3
			end
		end
		if width <= columns then
			return table.concat(parts)
		end
	end
	return ""
end

function M.tabline()
	local view = current_view()
	if not view then
		return ""
	end
	local toplevel = view.adapter.ctx.toplevel
	local total, done, changed = 0, 0, 0
	for _, file in view.files:iter() do
		local state = status(toplevel, file.path)
		total = total + 1
		done = done + (state == "viewed" and 1 or 0)
		changed = changed + (state == "changed" and 1 or 0)
	end
	local parts = { ("%%#TabLineSel# %d/%d viewed "):format(done, total) }
	if changed > 0 then
		parts[#parts + 1] = ("%%#DiagnosticWarn# %d changed since "):format(changed)
	end
	local comments = package.loaded.review and package.loaded.review.count() or 0
	if comments > 0 then
		parts[#parts + 1] = ("%%#DiagnosticInfo# %d comment%s "):format(comments, comments == 1 and "" or "s")
	end
	parts[#parts + 1] = "%#TabLineFill# "
	local bar = table.concat(parts)
	local used = vim.api.nvim_eval_statusline(bar, { use_tabline = true, maxwidth = 1000 }).width
	return bar .. fitting_hints(vim.o.columns - used)
end

---Show the bar in review tabs only. Other tabs list the tabs.
local function update_bar()
	vim.o.tabline = current_view() and "%!v:lua.require'pr'.tabline()" or "%!v:lua.require'bufferline'.tabpages()"
end

---Switch between two columns and one.
function M.toggle_layout()
	local view = current_view()
	if not view then
		vim.notify("review: open a review first (<Space>wr)")
		return
	end
	local unified = require("unified")
	unified.on = not unified.on
	unified.apply(view)
end

---Called by Diffview for every window that shows a file.
function M.on_window(win, layout)
	-- Both sides have to line up
	vim.wo[win][0].winbar = ""
	vim.wo[win][0].wrap = false
	vim.wo[win][0].conceallevel = 0
	vim.schedule(function()
		local view = current_view()
		if not view or not vim.api.nvim_win_is_valid(win) then
			return
		end
		local unified = require("unified")
		if layout == "diff1_plain" and unified.on then
			unified.show(view, win)
		elseif layout == "diff2_horizontal" and unified.on then
			-- A file that was added to the review after switching
			unified.apply(view)
		end
		if package.loaded.review then
			package.loaded.review.align()
		end
	end)
end

---Compare with a commit, or show uncommitted changes. An open review of the
---same thing is reused.
---@param base? string
function M.open(base)
	local lib = require("diffview.lib")
	for _, view in ipairs(vim.list_slice(lib.views)) do
		if view.pr_base == (base or "") and view.tabpage and vim.api.nvim_tabpage_is_valid(view.tabpage) then
			vim.api.nvim_set_current_tabpage(view.tabpage)
			vim.cmd("DiffviewRefresh")
			return
		end
	end
	vim.cmd("DiffviewOpen " .. (base or ""))
	local view = current_view()
	if view then
		view.pr_base = base or ""
		vim.t[view.tabpage].review = true
	end
	update_bar()
end

local group = vim.api.nvim_create_augroup("user.pr", {})

vim.api.nvim_create_autocmd({ "TabEnter", "TabClosed" }, { group = group, callback = vim.schedule_wrap(update_bar) })

vim.api.nvim_create_autocmd("FocusGained", {
	group = group,
	desc = "Pick up what the agent changed in the meantime",
	callback = function()
		if current_view() then
			vim.cmd("DiffviewRefresh")
			vim.cmd("redrawtabline")
		end
	end,
})

-- Draw the marks while the file list is drawn, so they never go stale
vim.api.nvim_set_decoration_provider(ns, {
	on_win = function(_, _, buf)
		local view = current_view()
		return view ~= nil and view.panel.bufid == buf
	end,
	on_line = function(_, _, buf, row)
		local view = current_view()
		local root = view and view.panel.components and view.panel.components.comp
		local comp = root and root:get_comp_on_line(row + 1)
		if view and comp and comp.name == "file" then
			local file = comp.context
			local state = status(view.adapter.ctx.toplevel, file.path)
			local text = { { " " } }
			if file.stats and file.stats.additions then
				if file.stats.additions > 0 then
					text[#text + 1] = { ("+%d "):format(file.stats.additions), "ReviewAdded" }
				end
				if file.stats.deletions > 0 then
					text[#text + 1] = { ("-%d "):format(file.stats.deletions), "ReviewRemoved" }
				end
			end
			text[#text + 1] = state == "viewed" and { "✓ ", "DiagnosticOk" }
				or state == "changed" and { "● ", "DiagnosticWarn" }
				or { "○ ", "Comment" }
			vim.api.nvim_buf_set_extmark(buf, ns, row, 0, {
				ephemeral = true,
				virt_text = text,
				virt_text_pos = "right_align",
			})
		end
	end,
})

return M
