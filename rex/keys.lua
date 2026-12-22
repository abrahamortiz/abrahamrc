-- Ported from the old tmux.conf: ctrl+a is the prefix.
local P = "ctrl+a>"

-- press the prefix twice to send ctrl+a to the terminal
rex.bind(P .. "ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- vi-style pane navigation
rex.bind(P .. "h", "pane.focus", { direction = "left" })
rex.bind(P .. "j", "pane.focus", { direction = "down" })
rex.bind(P .. "k", "pane.focus", { direction = "up" })
rex.bind(P .. "l", "pane.focus", { direction = "right" })

-- vi-style resizing; like `bind -r`, H/J/K/L keep resizing until escape or enter
rex.mode("resize", { exclusive = true })
for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind(P .. "shift+" .. key, "resize_repeat", { direction = dir })
	rex.bind("resize/shift+" .. key, "pane.resize", { direction = dir })
	rex.bind("resize/" .. key, "pane.resize", { direction = dir })
end
rex.bind("resize/enter", "client.mode.exit")

-- tmux defaults: $ renames the session, , renames the tab (window); < renames the pane
rex.bind(P .. "shift+4", "session.rename")
rex.bind(P .. ",", "client.tab.rename")
rex.bind(P .. "shift+7", "session_close")

-- move panes: ctrl+h/j/k/l moves the pane to that side, { } swaps it with the
-- previous/next pane, ! breaks it out to a new tab; . moves the tab to position N
for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind(P .. "ctrl+" .. key, "pane.move", { direction = dir })
end
rex.bind(P .. "shift+[", "swap_pane", { direction = "previous" })
rex.bind(P .. "shift+]", "swap_pane", { direction = "next" })
rex.bind(P .. "shift+1", "pane.move_to_new_tab")
rex.bind(P .. "m", "pane.move_to_tab") -- pick the tab to move the pane to
rex.bind(P .. ".", "move_tab")

-- reload the config
rex.bind(P .. "r", "client.config.reload")

-- worktrees (workmux add / remove); r is taken by reload, so review is v
rex.bind(P .. "w", "worktree")
rex.bind(P .. "v", "review")
rex.bind(P .. "x", "worktree_remove")
