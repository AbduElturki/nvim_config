-- Like an IDE: every split has its own bar with the files opened in it, in the
-- order <Tab> goes through them. The bar is the window's winbar.
local M = {}

local bar = "%!v:lua.require'bufferline'.render()"

---Whether a window shows a file and gets a bar. Diffs don't, as both sides have
---to line up.
function M.is_editor(win)
	local buf = vim.api.nvim_win_get_buf(win)
	return vim.api.nvim_win_get_config(win).relative == ""
		and vim.bo[buf].buftype == ""
		and vim.bo[buf].buflisted
		and not vim.wo[win].diff
		and not vim.t[vim.api.nvim_win_get_tabpage(win)].review
		and not vim.api.nvim_buf_get_name(buf):find("^%a+://")
end

---Files opened in a window.
local function files(win)
	return vim.tbl_filter(function(buf)
		return vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted
	end, vim.w[win].files or {})
end

local function add(win, bufs)
	local list = files(win)
	for _, buf in ipairs(bufs) do
		if not vim.list_contains(list, buf) then
			list[#list + 1] = buf
		end
	end
	vim.w[win].files = list
end

---Whether a window other than this one has the file in its bar.
local function elsewhere(buf, win)
	return vim.iter(vim.api.nvim_list_wins()):any(function(other)
		return other ~= win and vim.list_contains(files(other), buf)
	end)
end

---Give files that are in no bar to a window, so that none are open unseen.
local function adopt(bufs)
	local win = vim.api.nvim_get_current_win()
	if not M.is_editor(win) then
		win = vim.iter(vim.api.nvim_tabpage_list_wins(0)):find(M.is_editor)
	end
	if win then
		add(
			win,
			vim.tbl_filter(function(buf)
				return vim.api.nvim_buf_is_valid(buf)
					and vim.bo[buf].buflisted
					and vim.api.nvim_buf_get_name(buf) ~= ""
					and not elsewhere(buf, win)
			end, bufs)
		)
	end
end

local function update()
	local win = vim.api.nvim_get_current_win()
	if M.is_editor(win) then
		add(win, { vim.api.nvim_win_get_buf(win) })
		vim.wo[win][0].winbar = bar
	end
end

---Go to the next (1) or previous (-1) file of this split.
---@param step integer
function M.cycle(step)
	local list = files(0)
	for i, buf in ipairs(list) do
		if buf == vim.api.nvim_get_current_buf() then
			vim.api.nvim_set_current_buf(list[(i - 1 + step) % #list + 1])
			return
		end
	end
	vim.cmd(step > 0 and "bnext" or "bprevious")
end

---Take a file off a split's bar. It stays open if another split has it.
---Closing the last file of a split closes the split.
---@param buf? integer
---@param win? integer
function M.close(buf, win)
	buf = buf or vim.api.nvim_get_current_buf()
	win = win or vim.api.nvim_get_current_win()
	local keep = elsewhere(buf, win)
	if vim.bo[buf].modified and not keep then
		vim.notify("This file has unsaved changes", vim.log.levels.WARN)
		return
	end
	local list = files(win)
	if #list > 1 then
		for i, other in ipairs(list) do
			if other == buf then
				table.remove(list, i)
				if vim.api.nvim_win_get_buf(win) == buf then
					vim.api.nvim_win_set_buf(win, list[math.max(i - 1, 1)])
				end
				break
			end
		end
		vim.w[win].files = list
	elseif #vim.tbl_filter(M.is_editor, vim.api.nvim_tabpage_list_wins(0)) > 1 then
		vim.api.nvim_win_close(win, false)
	elseif keep then
		return
	end
	if not keep then
		vim.api.nvim_buf_delete(buf, {})
	end
	vim.cmd.redrawstatus({ bang = true })
end

---Called with a click on a file.
function M.click(buf)
	local win = vim.fn.getmousepos().winid
	if vim.api.nvim_win_is_valid(win) and vim.api.nvim_buf_is_valid(buf) then
		vim.api.nvim_set_current_win(win)
		vim.api.nvim_set_current_buf(buf)
	end
end

---Called with a click on the × of a file.
function M.click_close(buf)
	local win = vim.fn.getmousepos().winid
	if vim.api.nvim_win_is_valid(win) and vim.api.nvim_buf_is_valid(buf) then
		M.close(buf, win)
	end
end

---The icon's color on the background of the tab it is in.
local function icon_group(icon_hl, tab_hl)
	local name = tab_hl .. icon_hl
	if vim.fn.hlexists(name) == 0 then
		local fg = vim.api.nvim_get_hl(0, { name = icon_hl, link = false }).fg
		local bg = vim.api.nvim_get_hl(0, { name = tab_hl, link = false }).bg
		vim.api.nvim_set_hl(0, name, { fg = fg, bg = bg })
	end
	return name
end

local function escape(s)
	return (s:gsub("%%", "%%%%"))
end

function M.render()
	local win = vim.g.statusline_winid
	local current = vim.api.nvim_win_get_buf(win)
	local focused = win == vim.api.nvim_get_current_win()
	local bufs = files(win)

	local count = {}
	for _, buf in ipairs(bufs) do
		local tail = vim.fs.basename(vim.api.nvim_buf_get_name(buf))
		count[tail] = (count[tail] or 0) + 1
	end

	local tabs, at = {}, 1
	for i, buf in ipairs(bufs) do
		local path = vim.api.nvim_buf_get_name(buf)
		local tail = vim.fs.basename(path)
		local icon, icon_hl = require("icons").get(tail)
		local name = tail == "" and "[No Name]" or tail
		if tail ~= "" and count[tail] > 1 then
			name = vim.fs.basename(vim.fs.dirname(path)) .. "/" .. tail
		end
		local hl = buf ~= current and "TabInactive" or focused and "TabActive" or "TabVisible"
		local errors = vim.diagnostic.count(buf)[vim.diagnostic.severity.ERROR]
		local name_hl = errors and icon_group("DiagnosticError", hl) or hl
		local mark = vim.bo[buf].modified and "●" or "×"
		at = buf == current and i or at
		tabs[i] = {
			width = vim.fn.strdisplaywidth(name) + 6,
			text = ("%%%d@v:lua.require'bufferline'.click@%%#%sEdge#▎%%#%s#%s %%#%s#%s %%%d@v:lua.require'bufferline'.click_close@%s %%X"):format(
				buf,
				hl,
				icon_group(icon_hl, hl),
				icon,
				name_hl,
				escape(name),
				buf,
				mark
			),
		}
	end

	-- Drop files from the left until the current one fits. The minimap covers
	-- the end of the bar.
	local room = vim.api.nvim_win_get_width(win)
	local map = package.loaded["mini.map"] and MiniMap.current.win_data[vim.api.nvim_get_current_tabpage()]
	if map and vim.api.nvim_win_is_valid(map) and vim.fn.win_screenpos(win)[2] + room > vim.o.columns then
		room = room - vim.api.nvim_win_get_width(map)
	end
	local first, used = 1, 0
	for i = 1, at do
		used = used + (tabs[i] and tabs[i].width or 0)
		while used > room and first < i do
			used = used - tabs[first].width
			first = first + 1
		end
	end
	local parts = {}
	used = 0
	for i = first, #tabs do
		used = used + tabs[i].width
		if used > room and i > first then
			break
		end
		parts[#parts + 1] = tabs[i].text
	end
	return table.concat(parts) .. "%#TabLineFill#"
end

---The line above everything, only there with several tab pages.
function M.tabpages()
	local parts = {}
	for i, tab in ipairs(vim.api.nvim_list_tabpages()) do
		local review = vim.iter(vim.api.nvim_tabpage_list_wins(tab)):any(function(win)
			return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)):find("^diffview://") ~= nil
		end)
		local hl = tab == vim.api.nvim_get_current_tabpage() and "TabLineSel" or "TabLine"
		parts[i] = ("%%#%s#%%%dT %d %s "):format(hl, i, i, review and "Review" or "Files")
	end
	return table.concat(parts) .. "%T%#TabLineFill#"
end

local group = vim.api.nvim_create_augroup("user.bufferline", {})
vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, { group = group, callback = update })
-- A new split briefly shows the old file, so look again when it has settled
vim.api.nvim_create_autocmd("WinEnter", { group = group, callback = vim.schedule_wrap(update) })
vim.api.nvim_create_autocmd({ "VimEnter", "SessionLoadPost" }, {
	group = group,
	callback = vim.schedule_wrap(function()
		update()
		adopt(vim.api.nvim_list_bufs())
	end),
})
vim.api.nvim_create_autocmd("DiagnosticChanged", {
	group = group,
	desc = "Files with errors are red",
	callback = vim.schedule_wrap(function()
		vim.cmd.redrawstatus({ bang = true })
	end),
})
vim.api.nvim_create_autocmd("WinClosed", {
	group = group,
	desc = "Move the files of a closed split to another one",
	callback = function(ev)
		local left = files(tonumber(ev.match))
		vim.schedule(function()
			adopt(left)
		end)
	end,
})

return M
