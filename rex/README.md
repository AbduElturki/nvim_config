# Rex config

Agent tasks for the [Rex](https://www.superlogical.com/rex/docs) terminal, used
together with `lua/rex.lua`, `lua/worktree.lua` and `lua/pr.lua`.

Link both files into place, then run `rex config reload`:

```sh
mkdir -p ~/.config/rex
ln -s ~/.config/nvim/rex/init.lua ~/.config/nvim/rex/tasks.lua ~/.config/rex/
```

| Key | Action |
| --- | --- |
| `ctrl+s n` | New git worktree, with an agent that waits for you |
| `ctrl+s o` | Open a project or one of its worktrees, or any folder |
| `ctrl+s d` | Finish: remove the worktree and close its tab |
| `ctrl+s p` | Go to a project, or open it |
| `ctrl+s e` | Show or hide Neovim above the agent |
| `ctrl+s v` | Review the changes in Neovim |

Every project has a session named after it. Each tab in it is a checkout, with
Neovim on top and the agent and a shell below.

`appearance.sh` gives Rex an Umbreon look: a near-black frame (`umbreon`), a
yellow outline, and dark panes (`paint.zsh`, sourced from `~/.zshrc`).

Setup scripts in `~/.config/rex/setup/` are personal and not kept here.
