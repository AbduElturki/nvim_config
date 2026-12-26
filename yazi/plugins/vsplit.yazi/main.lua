--- @sync entry
-- Open like Enter does, but tell Neovim to use a vertical split
return {
	entry = function()
		local tab = cx.active
		local hovered = tab.current.hovered
		if #tab.selected == 0 and (not hovered or hovered.cha.is_dir) then
			return
		end
		local marker = io.open(os.getenv("NVIM_YAZI_VSPLIT"), "w")
		if marker then
			marker:close()
		end
		ya.emit("open", {})
	end,
}
