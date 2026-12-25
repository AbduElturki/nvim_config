#!/bin/sh
# Make Rex match Neovim: Fira Code with ligatures and the Tokyo Night palette.
# First turn on Remote Control in Rex under Settings > General. It can be
# turned off again afterwards.
set -e
theme="$HOME/.local/share/nvim/site/pack/core/opt/tokyonight.nvim/extras/ghostty/tokyonight_night"

rex do client.setting.terminal.typography.font value="Fira Code"
rex do client.setting.terminal.typography.size value=14
rex do client.setting.terminal.typography.line_height reset=true
rex do client.setting.terminal.advanced_fonts.ligatures value=true
rex do client.setting.interface.pane_padding.color value=automatic
rex do client.theme.import path="$theme"
rex do client.theme.change name=tokyonight_night
echo "Done"
