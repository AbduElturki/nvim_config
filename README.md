# ~/.config

| Folder | What |
| --- | --- |
| `nvim` | Neovim, mostly built on its own features |
| `rex` | [Rex](https://www.superlogical.com/rex/docs) terminal: tasks in git worktrees, see its [README](rex/README.md) |
| `zsh` | Pokémon prompt |

This repository is `~/.config` itself. To set it up on a Mac that already has
that folder (git stops if it would overwrite a file):

```sh
cd ~/.config
git init -b main
git remote add origin https://github.com/AbduElturki/nvim_config.git
git pull origin main
sh setup.sh
```

`setup.sh` needs [Homebrew](https://brew.sh). It installs what is missing and can
be run again. For Rust also run `rustup component add rust-analyzer`.

Other apps keep logins in `~/.config`, so `.gitignore` ignores everything that
it doesn't list. Add a line there to track another folder.
