-- Comments on code that are collected while reviewing, then sent to the agent
-- together. They live in this Neovim until sent.
local rex = require("rex")

local M = {}

local ns = vim.api.nvim_create_namespace("user.review")

---@class review.Comment
---@field buf integer
---@field mark integer Extmark that follows the code while it is edited
---@field name string Buffer name, to find the code again when it is reopened
---@field path string
---@field entry? string Path of the file in the review
---@field old boolean Refers to the version before the change
---@field first integer
---@field last integer
---@field code string[]
---@field text string
---@field height? integer Lines its box takes

local comments = {} ---@type review.Comment[]

---The file shown in a buffer, and whether it is the old side of a diff.
---@param buf integer
---@return string? path
---@return boolean old
---@return string? entry
local function file_of(buf)
	local name = vim.api.nvim_buf_get_name(buf)
	local lib = package.loaded["diffview.lib"]
	local view = lib and lib.get_current_view()
	local entry = view and view.cur_entry
	if vim.bo[buf].buftype == "" and vim.uv.fs_stat(name) then
		return vim.uv.fs_realpath(name), false, entry and entry.path
	end
	entry = name:find("^diffview://") and entry
	if entry and not name:find("diffview:///panels/", 1, true) then
		return vim.fs.joinpath(view.adapter.ctx.toplevel, entry.oldpath or entry.path), true, entry.path
	end
	return nil, false
end

---Update a comment's lines from its extmark.
---@param comment review.Comment
local function refresh(comment)
	if not vim.api.nvim_buf_is_loaded(comment.buf) then
		return
	end
	local mark = vim.api.nvim_buf_get_extmark_by_id(comment.buf, ns, comment.mark, { details = true })
	if mark[1] then
		local count = vim.api.nvim_buf_line_count(comment.buf)
		comment.first = math.min(mark[1] + 1, count)
		comment.last = math.max(comment.first, math.min(mark[3].end_row + 1, count))
		comment.code = vim.api.nvim_buf_get_lines(comment.buf, comment.first - 1, comment.last, false)
	end
end

---A comment as a box to show below the code.
---@param comment review.Comment
---@param width integer
local function box(comment, width)
	local inner = math.max(10, math.min(76, width - 6))
	local lines = {}
	for _, text in ipairs(vim.split(comment.text, "\n")) do
		repeat
			-- Break at a space if there is one
			local part = vim.fn.strcharpart(text, 0, inner)
			if vim.fn.strchars(text) > inner then
				part = part:match("^(.+) ") or part
			end
			lines[#lines + 1] = part
			text = text:sub(#part + 1):gsub("^ ", "")
		until text == ""
	end
	local border = "ReviewBorder"
	local result = { { { " ╭─ Comment " .. ("─"):rep(inner - 8) .. "╮", border } } }
	for _, text in ipairs(lines) do
		local pad = (" "):rep(inner - vim.fn.strdisplaywidth(text))
		result[#result + 1] = { { " │ ", border }, { text .. pad, "Normal" }, { " │", border } }
	end
	result[#result + 1] = { { " ╰" .. ("─"):rep(inner + 2) .. "╯", border } }
	return result
end

local pad_ns = vim.api.nvim_create_namespace("user.review.pad")

---Leave as much room on the other side of a diff as the comments take, so that
---both sides stay lined up.
function M.align()
	local lib = package.loaded["diffview.lib"]
	local view = lib and lib.get_current_view()
	local layout = view and view.cur_layout
	local a = layout and layout.a and layout.a.file and layout.a.file.bufnr
	local b = layout and layout.b and layout.b.file and layout.b.file.bufnr
	if not a or not b or not vim.api.nvim_buf_is_loaded(a) or not vim.api.nvim_buf_is_loaded(b) then
		return
	end
	local function text(buf)
		return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
	end
	local hunks ---@type integer[][]?
	for _, buf in ipairs({ a, b }) do
		vim.api.nvim_buf_clear_namespace(buf, pad_ns, 0, -1)
	end
	for _, comment in ipairs(comments) do
		if comment.buf == a or comment.buf == b then
			hunks = hunks or vim.text.diff(text(a), text(b), { result_type = "indices" }) --[[@as integer[][] ]]
			local from, to = comment.buf == a and 1 or 3, comment.buf == a and 3 or 1
			local line, shift = comment.last, 0
			for _, hunk in ipairs(hunks) do
				-- A side without lines gives the line before the change
				local first = hunk[from] + (hunk[from + 1] == 0 and 1 or 0)
				local other = hunk[to] + (hunk[to + 1] == 0 and 1 or 0)
				if line < first then
					break
				elseif line < first + hunk[from + 1] then
					line = math.min(other + line - first, math.max(other + hunk[to + 1] - 1, other - 1))
					shift = 0
					break
				end
				shift = other + hunk[to + 1] - first - hunk[from + 1]
			end
			local target = comment.buf == a and b or a
			line = math.max(1, math.min(line + shift, vim.api.nvim_buf_line_count(target)))
			local blank = {}
			for i = 1, comment.height do
				blank[i] = { { "" } }
			end
			vim.api.nvim_buf_set_extmark(target, pad_ns, line - 1, 0, { virt_lines = blank })
		end
	end
end

---@param comment review.Comment
local function draw(comment)
	local win = vim.fn.bufwinid(comment.buf)
	local lines = box(comment, win ~= -1 and vim.fn.getwininfo(win)[1].width - vim.fn.getwininfo(win)[1].textoff or 80)
	comment.height = #lines
	-- Cover the whole range, so that edits above and inside it are followed
	comment.mark = vim.api.nvim_buf_set_extmark(comment.buf, ns, comment.first - 1, 0, {
		id = comment.mark,
		end_row = comment.last - 1,
		sign_text = "»",
		sign_hl_group = "DiagnosticSignInfo",
		virt_lines = lines,
	})
	M.align()
end

---The comment on the cursor line, if any.
---@return integer? index
local function at_cursor()
	local buf, line = vim.api.nvim_get_current_buf(), vim.fn.line(".")
	for i, comment in ipairs(comments) do
		refresh(comment)
		if comment.buf == buf and line >= comment.first and line <= comment.last then
			return i
		end
	end
end

---@param index integer
local function delete(index)
	local comment = table.remove(comments, index)
	if vim.api.nvim_buf_is_valid(comment.buf) then
		vim.api.nvim_buf_del_extmark(comment.buf, ns, comment.mark)
	end
	M.align()
end

---Ask for a text of one or more lines.
---@param text string
---@param done fun(text: string)
local function edit(text, done)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(text, "\n"))
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "cursor",
		row = 1,
		col = 0,
		width = math.min(80, vim.o.columns - 4),
		height = 5,
		style = "minimal",
		title = " Comment ",
		footer = " Enter save · Shift+Enter or Ctrl+J new line · Esc q cancel ",
	})
	vim.wo[win].wrap = true
	vim.wo[win].linebreak = true
	vim.bo[buf].autocomplete = false
	local function save()
		local result = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
		vim.cmd.stopinsert()
		vim.api.nvim_win_close(win, true)
		done(vim.trim(result))
	end
	vim.keymap.set({ "i", "n" }, "<CR>", save, { buffer = buf })
	vim.keymap.set("i", "<S-CR>", "<C-j>", { buffer = buf })
	vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = buf, nowait = true })
	vim.cmd("startinsert!")
end

---Comment on the current line or selection. On a line that already has a
---comment this edits it, and clearing the text deletes it.
function M.comment()
	local buf = vim.api.nvim_get_current_buf()
	local path, old, entry = file_of(buf)
	if not path then
		vim.notify("review: this buffer has no file", vim.log.levels.WARN)
		return
	end
	local first, last = vim.fn.line("."), vim.fn.line(".")
	local index
	if vim.fn.mode():find("^[vV\22]") then
		first, last = math.min(first, vim.fn.line("v")), math.max(first, vim.fn.line("v"))
		vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
	else
		index = at_cursor()
	end
	edit(index and comments[index].text or "", function(text)
		if not text:find("%S") then
			if index then
				delete(index)
			end
			return
		end
		local comment = index and comments[index]
		if comment then
			comment.text = text
		else
			comment = {
				buf = buf,
				name = vim.api.nvim_buf_get_name(buf),
				path = path,
				entry = entry,
				old = old,
				first = first,
				last = last,
				code = vim.api.nvim_buf_get_lines(buf, first - 1, last, false),
				text = text,
			}
			comments[#comments + 1] = comment
		end
		draw(comment)
		vim.cmd.redrawtabline()
	end)
end

---@return integer
function M.count()
	return #comments
end

local function sort()
	vim.tbl_map(refresh, comments)
	table.sort(comments, function(a, b)
		if a.path ~= b.path then
			return a.path < b.path
		elseif a.first ~= b.first then
			return a.first < b.first
		end
		return a.old and not b.old
	end)
end

---Put the cursor on a comment, opening its file.
---@param comment review.Comment
local function jump(comment)
	local function place()
		for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			if vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)) == comment.name then
				vim.api.nvim_set_current_win(win)
				local count = vim.api.nvim_buf_line_count(0)
				vim.api.nvim_win_set_cursor(win, { math.min(comment.first, count), 0 })
				vim.cmd("normal! zv")
				return true
			end
		end
	end
	if place() then
		return
	end
	local lib = package.loaded["diffview.lib"]
	local view = lib and lib.get_current_view()
	if view and view.set_file_by_path and comment.entry then
		-- Diffview opens files in the background
		view:set_file_by_path(comment.entry, true, true)
		local tries = 0
		local function retry()
			tries = tries + 1
			if not place() and tries < 40 then
				vim.defer_fn(retry, 50)
			end
		end
		vim.defer_fn(retry, 50)
	elseif comment.old then
		vim.notify("review: open the review to see the old version", vim.log.levels.WARN)
	else
		vim.cmd.edit(vim.fn.fnameescape(comment.path))
		place()
	end
end

---Go to the next or previous comment.
---@param step 1|-1
function M.go(step)
	if #comments == 0 then
		vim.notify("review: no comments yet")
		return
	end
	sort()
	local name, line = vim.api.nvim_buf_get_name(0), vim.fn.line(".")
	local path, old = file_of(0)
	path = path or name
	local target
	for i = step == 1 and 1 or #comments, step == 1 and #comments or 1, step do
		local comment = comments[i]
		local here = { path, line, old and 0 or 1 }
		local there = { comment.path, comment.first, comment.old and 0 or 1 }
		local order = 0
		for k = 1, 3 do
			if order == 0 and here[k] ~= there[k] then
				order = there[k] > here[k] and 1 or -1
			end
		end
		if order == step then
			target = comment
			break
		end
	end
	jump(target or comments[step == 1 and 1 or #comments])
end

---Pick a comment to go to.
function M.list()
	if #comments == 0 then
		vim.notify("review: no comments yet")
		return
	end
	sort()
	vim.ui.select(comments, {
		prompt = "Comments",
		format_item = function(comment)
			local where = vim.fn.fnamemodify(comment.path, ":t") .. ":" .. comment.first
			return ("%s%s  %s"):format(where, comment.old and " (old)" or "", (comment.text:gsub("\n", " ")))
		end,
	}, function(comment)
		if comment then
			jump(comment)
		end
	end)
end

---Find a comment's code again after the file was changed by something else.
---@param comment review.Comment
local function relocate(comment)
	local lines = vim.api.nvim_buf_get_lines(comment.buf, 0, -1, false)
	local size, best = #comment.code, nil
	for first = 1, #lines - size + 1 do
		if vim.deep_equal(vim.list_slice(lines, first, first + size - 1), comment.code) then
			if not best or math.abs(first - comment.first) < math.abs(best - comment.first) then
				best = first
			end
		end
	end
	comment.first = math.min(best or comment.first, #lines)
	comment.last = math.min(comment.first + size - 1, #lines)
end

vim.api.nvim_create_autocmd({ "BufReadPost", "BufWinEnter" }, {
	group = vim.api.nvim_create_augroup("user.review", {}),
	desc = "Show comments again when their file is reopened or reloaded",
	callback = function(ev)
		local name = vim.api.nvim_buf_get_name(ev.buf)
		for _, comment in ipairs(comments) do
			if comment.name == name and (comment.buf ~= ev.buf or ev.event == "BufReadPost") then
				if comment.buf ~= ev.buf then
					comment.buf, comment.mark = ev.buf, nil
				end
				relocate(comment)
				draw(comment)
			end
		end
	end,
})

---@param dir string Directory that paths are shown relative to
---@return string
local function format(dir)
	local parts = { "Review comments on your changes:" }
	for i, comment in ipairs(comments) do
		local lines = comment.first == comment.last and comment.first or (comment.first .. "-" .. comment.last)
		parts[#parts + 1] = ("%d. %s:%s%s\n%s\n%s"):format(
			i,
			vim.fs.relpath(dir, comment.path) or comment.path,
			lines,
			comment.old and " (in the version before your change)" or "",
			"   > " .. table.concat(comment.code, "\n   > "),
			"   " .. comment.text:gsub("\n", "\n   ")
		)
	end
	return table.concat(parts, "\n\n")
end

---Send every comment to the agent in this tab. They are kept if that fails.
function M.submit()
	if #comments == 0 then
		vim.notify("review: no comments yet")
		return
	end
	sort()
	rex.send_to_agent(format, function()
		for i = #comments, 1, -1 do
			delete(i)
		end
		vim.cmd.redrawtabline()
	end)
end

return M
