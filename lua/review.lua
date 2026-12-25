-- Comments on code that are collected while reviewing, then sent to the agent
-- together. They live in this Neovim until sent.
local rex = require("rex")

local M = {}

local ns = vim.api.nvim_create_namespace("user.review")

---@class review.Comment
---@field buf integer
---@field mark integer Extmark that follows the code while it is edited
---@field path string
---@field old boolean Refers to the version before the change
---@field first integer
---@field last integer
---@field code string[]
---@field text string

local comments = {} ---@type review.Comment[]

---The file shown in a buffer, and whether it is the old side of a diff.
---@param buf integer
---@return string? path
---@return boolean old
local function file_of(buf)
	local name = vim.api.nvim_buf_get_name(buf)
	if vim.bo[buf].buftype == "" and vim.uv.fs_stat(name) then
		return vim.uv.fs_realpath(name), false
	end
	local lib = name:find("^diffview://") and package.loaded["diffview.lib"]
	local view = lib and lib.get_current_view()
	local entry = view and view.cur_entry
	if entry and not name:find("diffview:///panels/", 1, true) then
		return vim.fs.joinpath(view.adapter.ctx.toplevel, entry.oldpath or entry.path), true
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

---@param comment review.Comment
local function draw(comment)
	-- Cover the whole range, so that edits above and inside it are followed
	comment.mark = vim.api.nvim_buf_set_extmark(comment.buf, ns, comment.first - 1, 0, {
		id = comment.mark,
		end_row = comment.last - 1,
		sign_text = "»",
		sign_hl_group = "DiagnosticSignInfo",
		virt_lines = { { { "  » " .. comment.text, "DiagnosticVirtualTextInfo" } } },
	})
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
end

---Comment on the current line or selection. On a line that already has a
---comment this edits it, and clearing the text deletes it.
function M.comment()
	local buf = vim.api.nvim_get_current_buf()
	local path, old = file_of(buf)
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
	vim.ui.input({ prompt = "Comment: ", default = index and comments[index].text }, function(text)
		if not text then
			return
		end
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
				path = path,
				old = old,
				first = first,
				last = last,
				code = vim.api.nvim_buf_get_lines(buf, first - 1, last, false),
				text = text,
			}
			comments[#comments + 1] = comment
		end
		draw(comment)
	end)
end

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
			"   " .. comment.text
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
	vim.tbl_map(refresh, comments)
	table.sort(comments, function(a, b)
		if a.path ~= b.path then
			return a.path < b.path
		end
		return a.first < b.first
	end)
	rex.send_to_agent(format, function()
		for i = #comments, 1, -1 do
			delete(i)
		end
	end)
end

return M
