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
| `ctrl+s d` | Finish: close the tab, and remove its worktree |
| `ctrl+s p` | Go to a project, or open it |
| `ctrl+s e` | Show or hide Neovim above the agent |
| `ctrl+s v` | Review the changes in Neovim |

Every project has a session named after it, or after its path outside
`~/Workspace`. Each tab in it is a checkout, with
Neovim on top and the agent and a shell below.

`appearance.sh` gives Rex an Umbreon look that matches Neovim: dark panes
(`umbreon`) and a yellow outline.

`task` does the git side and also works by itself, see `task help`. Check it with
`sh rex/task_test.sh`. Every key works in any folder. Without git there are no
worktrees or reviews: `ctrl+s n` opens the folder and `ctrl+s d` closes its tab.

Projects are looked for in `~/Workspace`. To look elsewhere too, add folders to
`~/.config/rex/folders`, one on each line.

That file and the setup scripts in `~/.config/rex/setup/` are personal and not kept here.
