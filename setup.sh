#!/bin/sh
# Set up a Mac for this configuration. Installs only what is missing and is safe
# to run again: sh ~/.config/setup.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
step() { printf '\n==> %s\n' "$1"; }

if [ "$here" != "$HOME/.config" ]; then
	echo "This has to be in ~/.config, but it is in $here"
	exit 1
fi
if ! command -v brew >/dev/null; then
	echo "Install Homebrew first: https://brew.sh"
	exit 1
fi

step "Programs"
missing=
for name in neovim fzf ripgrep fd jq yazi tree-sitter-cli \
	stylua ruff clang-format emmylua_ls pyright; do
	brew list --formula "$name" >/dev/null 2>&1 || missing="$missing $name"
done
if [ -n "$missing" ]; then
	# shellcheck disable=SC2086 # one word for each program
	HOMEBREW_NO_INSTALL_UPGRADE=1 brew install $missing
else
	echo "All installed"
fi
if ! ls "$HOME/Library/Fonts"/FiraCode* /Library/Fonts/FiraCode* 2>/dev/null | grep -q .; then
	brew install --cask font-fira-code
fi

step "Shell"
if [ ! -d "$HOME/.oh-my-zsh" ]; then
	git clone -q --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
fi
touch "$HOME/.zshrc"
add() {
	grep -qF "$1" "$HOME/.zshrc" && return
	printf '%s\n' "$2" >>"$HOME/.zshrc"
	echo "Added to ~/.zshrc: $2"
}
# shellcheck disable=SC2016 # expanded by zsh
add 'oh-my-zsh.sh' 'plugins=(git); source ~/.oh-my-zsh/oh-my-zsh.sh'
add 'zsh/pokemon.zsh' 'source ~/.config/zsh/pokemon.zsh'
sh "$here/zsh/get-sprites.sh" || echo "Couldn't download the sprites. The prompt works without them"

step "Neovim plugins"
NVIM_SETUP=1 nvim --headless -c 'qa!'
echo

step "Rex"
if command -v rex >/dev/null; then
	rex config reload || echo "Open Rex, then run: rex config reload"
	echo "For the theme, turn on Remote Control in Rex under Settings > General, then run:"
	echo "  $here/rex/appearance.sh"
else
	echo "Not installed. Get it from https://www.superlogical.com/rex and run this again"
fi

step "Done. Open a new terminal"
