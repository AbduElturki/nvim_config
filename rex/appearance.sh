#!/bin/sh
# Make Rex look like Umbreon: a near-black frame around dark panes that match
# Neovim, a yellow outline, and an easy to read Fira Code. Rex changes the
# theme's background a little before using it for the frame.
#
# First turn on Remote Control in Rex under Settings > General. It can be
# turned off again afterwards. To undo the colors, pick another theme in
# Settings > Themes.
set -e
here=$(cd "$(dirname "$0")" && pwd)

if ! grep -q 'rex/paint.zsh' ~/.zshrc; then
	echo "New terminals would be the wrong color. Add this line to ~/.zshrc first:"
	echo "  source $here/paint.zsh"
	exit 1
fi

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

# Panes that are already open
rex ls --json | jq -r '.sessions[].session_id' | while read -r session; do
	rex block ls -s "$session" --json | jq -r '.blocks[].block_id' | while read -r block; do
		pid=$(rex block call -s "$session" -b "$block" process | jq -r '.foreground.pid // empty')
		tty=$([ -n "$pid" ] && ps -o tty= -p "$pid" | tr -d ' ')
		case $tty in tty*) printf '\033]10;#f4f7fa\007\033]11;#1a1d23\007' >"/dev/$tty" ;; esac
	done
done

set_to theme.import path="$here/umbreon"
set_to setting.interface.appearance.scheme value=dark
echo "Done"
