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
| `ctrl+s n` | New task: an agent in its own git worktree |
| `ctrl+s e` | Show or hide Neovim beside the agent |
| `ctrl+s v` | Review the changes in Neovim |

Setup scripts in `~/.config/rex/setup/` are personal and not kept here.
