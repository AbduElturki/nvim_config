vim.loader.enable()

vim.g.mapleader = " "
vim.g.maplocalleader = ","

require("options")
require("plugins")
require("lsp")
require("keymaps")
require("autocmds")
require("breadcrumb")
require("bufferline")
require("session")
