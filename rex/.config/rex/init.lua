-- Rex config. Keys follow the old tmux setup: prefix ctrl+space, then a key.

-- ── Prefix keys (from ~/.tmux.conf) ──────────────────────────────────────────

rex.bind("ctrl+space>ctrl+space", "pane.send_key", { key = "ctrl+space" })
rex.bind("ctrl+space>shift+r", "client.config.reload")
rex.bind("ctrl+space>enter", "pane.split", { direction = "down" })
rex.bind("ctrl+space>\\", "pane.split", { direction = "right" })
rex.bind("ctrl+space>c", "client.tab.new")
rex.bind("ctrl+space>ctrl+p", "client.tab.previous")
rex.bind("ctrl+space>ctrl+n", "client.tab.next")
rex.bind("ctrl+space>1", "client.tab.goto", { index = 1 })
rex.bind("ctrl+space>2", "client.tab.goto", { index = 2 })
rex.bind("ctrl+space>3", "client.tab.goto", { index = 3 })
rex.bind("ctrl+space>4", "client.tab.goto", { index = 4 })
rex.bind("ctrl+space>5", "client.tab.goto", { index = 5 })
rex.bind("ctrl+space>6", "client.tab.goto", { index = 6 })
rex.bind("ctrl+space>7", "client.tab.goto", { index = 7 })
rex.bind("ctrl+space>8", "client.tab.goto", { index = 8 })
rex.bind("ctrl+space>9", "client.tab.goto", { index = 9 })
rex.bind("ctrl+space>s", "session.switch")
rex.bind("ctrl+space>r", "session.rename")
rex.bind("ctrl+space>w", "client.tab.rename")

-- tmux defaults that muscle memory still reaches for.
rex.bind("ctrl+space>z", "pane.zoom")
rex.bind("ctrl+space>x", "pane.close")
rex.bind("ctrl+space>[", "pane.copy_mode.enter")
