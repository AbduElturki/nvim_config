#!/bin/sh
# Make Rex look like Umbreon: dark panes that match Neovim, a yellow outline and
# an easy to read Fira Code.
#
# First turn on Remote Control in Rex under Settings > General. It can be
# turned off again afterwards. To undo the colors, pick another theme in
# Settings > Themes.
set -e
here=$(cd "$(dirname "$0")" && pwd)

app=$(rex client ls --json | jq -r '[.clients[] | select(.info.kind == "app" and .info.platform == "macos")][0].client_id // empty')
if [ -z "$app" ]; then
	echo "The Rex app isn't running"
	exit 1
fi
set_to() { rex -C "$app" do "client.$1" "$2"; }

set_to setting.terminal.typography.font value="Fira Code"
set_to setting.terminal.typography.style value=Medium
set_to setting.terminal.typography.size value=15
set_to setting.terminal.advanced_fonts.ligatures value=true
# Brightens faint text, such as Claude's grey
set_to setting.terminal.colors.contrast value=true
set_to setting.interface.pane_padding.color value=always
set_to setting.interface.appearance.tint value=true
set_to setting.interface.active_panes.active_border value=true
set_to setting.interface.active_panes.active_border_color value=yellow

set_to theme.import path="$here/umbreon"
set_to setting.interface.appearance.scheme value=dark
echo "Done"
