#!/bin/sh
# Download the sprites for pokemon.zsh. They aren't in this repository because
# the artwork is Nintendo's. Text versions by the pokemon-colorscripts project.
set -e
dir=~/.local/share/pokemon
mkdir -p "$dir"
for name in piplup rowlet rotom raichu-alola; do
	curl -sSfL -o "$dir/$name.txt" \
		"https://gitlab.com/phoneybadger/pokemon-colorscripts/-/raw/main/colorscripts/small/regular/$name"
done
