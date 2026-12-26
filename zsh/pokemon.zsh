# Pokémon prompt. Each terminal gets a random partner. Source it at the end of
# ~/.zshrc, after oh-my-zsh, which provides git_prompt_info.
#
#   (•ө•) review-it ◓ readme-chart* ❯                         Piplup fainted (1)
#
# The star means uncommitted changes. "pokemon" picks another partner, and
# "pokemon rowlet" a certain one. Shows its sprite if get-sprites.sh was run.

[[ $COLORTERM == (truecolor|24bit) ]] || zmodload zsh/nearcolor
zmodload zsh/datetime
autoload -Uz add-zsh-hook
setopt prompt_subst transient_rprompt

# Color, face, and face after a failed command
typeset -gA _pokedex=(
	piplup '#82c0ff (•ө•) (×ө×)'
	rowlet '#addb9f {●v●} {×v×}'
	rotom  '#ffb07a <●▿●> <×_×>'
	raichu '#ffd94a (•‿•)~ (×_×)~'
)

pokemon() {
	local name=${1:l} asked=$_partner
	if [[ -z $name ]]; then
		local others=(${(k)_pokedex:#$_partner})
		name=$others[RANDOM%$#others+1]
	elif [[ -z $_pokedex[$name] ]]; then
		print -u2 "Choose from: ${(kj:, :)_pokedex}"
		return 1
	fi
	local entry=(${=_pokedex[$name]})
	typeset -g _partner=$name _color=$entry[1] _face=$entry[2]
	# A bare ) would end the condition in the prompt
	typeset -g _fainted=${entry[3]//)/%)}
	[[ -t 1 ]] || return 0
	local sprite=~/.local/share/pokemon/${name/raichu/raichu-alola}.txt
	# A new terminal only has room for it if it is tall, but asking always shows it
	if [[ -r $sprite ]] && [[ -n $asked || $LINES -ge 30 ]]; then
		print -r -- "$(<$sprite)"
	fi
	print -P "%F{$_color}Go, ${(C)name}!%f"
}

ZSH_THEME_GIT_PROMPT_PREFIX='%F{#8994a3}◓ %F{#cdd4dd}'
ZSH_THEME_GIT_PROMPT_SUFFIX='%f '
ZSH_THEME_GIT_PROMPT_DIRTY='%F{#ffd94a}*'
ZSH_THEME_GIT_PROMPT_CLEAN=''

_pokemon_start() { _started=$EPOCHSECONDS }
_pokemon_stop() {
	local s=$(( EPOCHSECONDS - ${_started:-$EPOCHSECONDS} ))
	unset _started
	_took=
	(( s < 5 )) || _took="$(( s / 60 ))m $(( s % 60 ))s "
	_took=${_took#0m }
}
add-zsh-hook preexec _pokemon_start
add-zsh-hook precmd _pokemon_stop

PROMPT='%B%(?.%F{$_color}$_face.%F{#ff5f66}$_fainted)%b %F{#f4f7fa}%1~ $(git_prompt_info)%B%F{$_color}❯%f%b '
# 130 is ctrl+c
RPROMPT='%F{#8994a3}$_took%(?..%(130?.${(C)_partner} got away.%F{#ff5f66}${(C)_partner} fainted (%?%)))%f'

# Folders in yellow for ls, and matching colors in fzf
export LSCOLORS=Dxgxfxdxcxegedabagacad
export FZF_DEFAULT_OPTS="$FZF_DEFAULT_OPTS --color=fg:#cdd4dd,bg:-1,hl:#ffd94a,fg+:#f4f7fa,bg+:#262b34,hl+:#ffd94a,prompt:#ffd94a,pointer:#ffd94a,marker:#addb9f,info:#8994a3,spinner:#ffd94a,border:#505a69"

pokemon
