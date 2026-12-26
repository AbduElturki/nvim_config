-- One-column diff for review mode: the new file, with the old lines drawn above
-- what replaced them.
local M = {}

local ns = vim.api.nvim_create_namespace("user.unified")
local context = 6

M.on = false

---Lines of the old version of a review entry.
local function old_lines(view, entry)
	local result = vim.system(
		{ "git", "show", entry.revs.a:object_name() .. ":" .. (entry.oldpath or entry.path) },
		{ cwd = view.adapter.ctx.toplevel }
	):wait()
	-- A new file has no old version
	local text = result.code == 0 and result.stdout or ""
	return not text:find("%z") and vim.split(text:gsub("\n$", ""), "\n") or nil, text == ""
end

---@return integer[][]? hunks Of { old start, old count, new start, new count }
local function draw(view, win)
	local buf = vim.api.nvim_win_get_buf(win)
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	local old, empty = old_lines(view, view.cur_entry)
	if not old then
		return
	end
	local new = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	local gone = vim.api.nvim_buf_get_name(buf):find("^diffview://") and #new == 1 and new[1] == ""
	local hunks = vim.text.diff(
		empty and "" or table.concat(old, "\n") .. "\n",
		gone and "" or table.concat(new, "\n") .. "\n",
		{ result_type = "indices", algorithm = "histogram" }
	)
	-- The file may be open for editing as well, so only draw in this window
	vim.api.nvim__ns_set(ns, { wins = { win } })
	local width = vim.api.nvim_win_get_width(win)
	local tab = (" "):rep(vim.bo[buf].tabstop)
	for _, hunk in ipairs(hunks) do
		local old_start, old_count, new_start, new_count = unpack(hunk)
		for line = new_start, new_start + new_count - 1 do
			vim.api.nvim_buf_set_extmark(buf, ns, line - 1, 0, { line_hl_group = "DiffAdd" })
		end
		if old_count > 0 then
			local lines = {}
			for i = old_start, old_start + old_count - 1 do
				local text = old[i]:gsub("\t", tab)
				text = text .. (" "):rep(width - vim.fn.strdisplaywidth(text))
				lines[#lines + 1] = { { text, "ReviewOld" } }
			end
			-- Without new lines, the hunk comes after line new_start
			local above = new_count > 0 or new_start == 0
			vim.api.nvim_buf_set_extmark(buf, ns, math.max(new_start - 1, 0), 0, {
				virt_lines = lines,
				virt_lines_above = above,
			})
		end
	end
	return hunks
end

---Fold what hasn't changed, and show old lines above the first line.
local function fold(win, hunks)
	vim.api.nvim_win_call(win, function()
		vim.wo.diff = false
		vim.wo.foldmethod = "manual"
		vim.wo.foldenable = true
		vim.wo.foldlevel = 0
		vim.cmd("normal! zE")
		local from = 1
		local function add(to)
			if to > from then
				vim.cmd(("%d,%dfold"):format(from, to))
			end
		end
		for _, hunk in ipairs(hunks) do
			add(hunk[3] - context - 1)
			from = hunk[3] + hunk[4] + context
		end
		add(vim.fn.line("$"))
		local first = hunks[1]
		if first then
			vim.api.nvim_win_set_cursor(0, { math.max(first[3], 1), 0 })
			if first[3] <= 1 and first[2] > 0 then
				local fill = math.min(first[2], vim.api.nvim_win_get_height(0) - 2)
				vim.fn.winrestview({ topline = 1, topfill = fill })
			end
		end
	end)
end

---Called when a review shows a file in a window.
function M.show(view, win)
	if vim.api.nvim_win_is_valid(win) and view.cur_entry then
		local hunks = draw(view, win)
		if hunks then
			fold(win, hunks)
		end
	end
end

local function main_window(view)
	local main = view and view.cur_layout and view.cur_layout:get_main_win()
	return main and main.id and vim.api.nvim_win_is_valid(main.id) and main.id or nil
end

---Show every file of the review in the chosen layout.
function M.apply(view)
	local name = M.on and "diff_1" or "diff_2_hor"
	local class = require("diffview.scene.layouts." .. name)[M.on and "Diff1" or "Diff2Hor"]
	for _, entry in view.files:iter() do
		if entry.kind ~= "conflicting" and entry.layout.class ~= class then
			entry:convert_layout(class)
		end
	end
	if view.cur_entry then
		view:set_file(view.cur_entry, false)
	end
end

---Go to the next (1) or previous (-1) change.
function M.go(step)
	local line, target = vim.fn.line("."), nil
	for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {})) do
		local at = mark[2] + 1
		-- Added lines have a mark each. Count only the first of a block.
		local before = #vim.api.nvim_buf_get_extmarks(0, ns, { at - 2, 0 }, { at - 2, -1 }, {}) > 0
		if at == 1 or not before then
			if step == 1 and at > line and not target or step == -1 and at < line then
				target = at
			end
		end
	end
	if target then
		vim.api.nvim_win_set_cursor(0, { target, 0 })
	end
end

vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave", "BufReadPost" }, {
	group = vim.api.nvim_create_augroup("user.unified", {}),
	desc = "Keep the one-column diff up to date while editing",
	callback = vim.schedule_wrap(function()
		local lib = package.loaded["diffview.lib"]
		local view = M.on and lib and lib.get_current_view()
		local win = view and view.cur_entry and main_window(view)
		if win then
			draw(view, win)
		end
	end),
})

return M
