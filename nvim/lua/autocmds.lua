local group = vim.api.nvim_create_augroup("user", {})
local autocmd = vim.api.nvim_create_autocmd

autocmd("FileType", {
	group = group,
	desc = "Treesitter highlighting, except in very large files",
	callback = function(ev)
		local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(ev.buf))
		if not stat or stat.size < 1024 * 1024 then
			pcall(vim.treesitter.start, ev.buf)
		end
	end,
})

autocmd("FileType", {
	group = group,
	pattern = { "markdown", "text", "gitcommit" },
	desc = "Wrap prose, and hide Markdown's symbols except on the cursor line",
	callback = function(ev)
		if vim.api.nvim_get_current_buf() ~= ev.buf or vim.wo.diff or vim.t.review then
			return
		end
		local wo = vim.wo[0][0]
		wo.wrap = true
		wo.linebreak = true
		wo.breakindent = true
		wo.breakindentopt = "list:-1"
		vim.bo.formatlistpat = [[^\s*\d\+[.)]\s\+\|^\s*[-*+]\s\+]]
		wo.colorcolumn = ""
		wo.conceallevel = ev.match == "markdown" and 2 or 0
		-- Move by what you see, except with a count
		for _, key in ipairs({ "j", "k" }) do
			vim.keymap.set({ "n", "x" }, key, function()
				return vim.v.count == 0 and "g" .. key or key
			end, { buffer = ev.buf, expr = true })
		end
	end,
})

---How many spaces a file indents with, from its first lines.
local function indent_width(buf)
	local count, best, previous = {}, nil, 0
	for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 200, false)) do
		if line:find("%S") then
			local indent = #line:match("^ *")
			local step = indent - previous
			if step >= 2 and step <= 8 then
				count[step] = (count[step] or 0) + 1
				best = (not best or count[step] > count[best]) and step or best
			end
			previous = indent
		end
	end
	return best or vim.fn.shiftwidth()
end

autocmd("BufWinEnter", {
	group = group,
	desc = "One indent guide per level",
	callback = function(ev)
		if vim.bo[ev.buf].buftype == "" then
			local prose = vim.list_contains({ "markdown", "text", "gitcommit" }, vim.bo[ev.buf].filetype)
			local guide = prose and " " or "│" .. (" "):rep(indent_width(ev.buf) - 1)
			vim.wo[0][0].listchars = vim.go.listchars:gsub("leadmultispace:[^,]*", "leadmultispace:" .. guide)
		end
	end,
})

local function disk_mtime(buf)
	local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
	return stat and ("%d.%d"):format(stat.mtime.sec, stat.mtime.nsec)
end

autocmd({ "BufReadPost", "BufWritePost" }, {
	group = group,
	desc = "Remember which version of the file this buffer is based on",
	callback = function(ev)
		vim.b[ev.buf].disk_mtime = disk_mtime(ev.buf)
	end,
})

local timer = assert(vim.uv.new_timer())
autocmd({ "InsertLeave", "TextChanged" }, {
	group = group,
	desc = "Auto-save",
	callback = function(ev)
		timer:start(
			135,
			0,
			vim.schedule_wrap(function()
				if not vim.api.nvim_buf_is_valid(ev.buf) then
					return
				end
				local bo = vim.bo[ev.buf]
				if
					bo.modified
					and bo.modifiable
					and not bo.readonly
					and bo.buftype == ""
					and vim.api.nvim_buf_get_name(ev.buf) ~= ""
				then
					-- Never write over changes made by an agent or another program
					local mtime = disk_mtime(ev.buf)
					if mtime and mtime ~= vim.b[ev.buf].disk_mtime then
						vim.notify(
							"Not auto-saved: file changed on disk (:e! loads it, :w! keeps yours)",
							vim.log.levels.WARN
						)
						return
					end
					vim.api.nvim_buf_call(ev.buf, function()
						vim.cmd("silent! lockmarks update")
					end)
				end
			end)
		)
	end,
})

autocmd("TextYankPost", {
	group = group,
	desc = "Flash yanked text",
	callback = function()
		vim.hl.hl_op()
	end,
})

autocmd({ "VimEnter", "DirChanged" }, {
	group = group,
	desc = "Make :make build CMake projects",
	callback = function()
		if vim.fn.filereadable("CMakeLists.txt") == 1 then
			vim.go.makeprg = "cmake --build build"
		else
			vim.cmd("set makeprg&")
		end
	end,
})
