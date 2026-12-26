-- Migrated from ~/.config/tmux/tmux.conf (prefix ctrl+s).

-- Press the prefix twice to send ctrl+s to the program in the pane.
rex.bind("ctrl+s>ctrl+s", "pane.send_key", { key = "ctrl+s" })

rex.bind("ctrl+s>r", "client.config.reload")

rex.bind("ctrl+s>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+s>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+s>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+s>l", "pane.focus", { direction = "right" })

-- Agent tasks: ctrl+s n (new worktree), ctrl+s o (open folder), ctrl+s d (finish), ctrl+s e (Neovim), ctrl+s v (review)
require("tasks")
