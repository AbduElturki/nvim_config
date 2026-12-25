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
