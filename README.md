# abrahamrc

Personal configuration files for Neovim and a few other tools.

## Structure

```
├── nvim/          # Neovim configuration (init.lua, config/ and plugins/)
├── opencode/      # opencode configuration (model and TUI theme)
├── rex/           # Rex terminal config: worktree actions and key bindings
├── tinycast/      # tinycast launcher settings
└── LICENSE
```

## Neovim

A Neovim setup using the native `vim.pack` plugin manager (Neovim 0.12+). See
[nvim/README.md](nvim/README.md) for the full plugin list.

- **Editing**: mini.ai, mini.pairs, LuaSnip, friendly-snippets
- **Completion**: blink.cmp
- **LSP**: nvim-lspconfig, mason, mason-lspconfig, mason-tool-installer
- **Formatting and linting**: conform, nvim-lint
- **Search**: fzf-lua (files, grep, LSP pickers and `vim.ui.select`)
- **Treesitter**: nvim-treesitter (`main` branch), auto-installs parsers for
  detected filetypes
- **Git**: gitsigns, diffview
- **UI**: kanagawa (colorscheme), alpha (dashboard), mini.statusline,
  mini.clue, mini.notify, mini.icons, aerial (symbol outline), zen-mode
- **Files and buffers**: oil, mini.bufremove
- **Markdown**: render-markdown, live-preview

## Rex

`init.lua` loads `actions.lua` (custom actions) and `keys.lua` (key bindings).

- **Prefix `ctrl+a`**: `h`/`j`/`k`/`l` move between panes. `H`/`J`/`K`/`L` resize
  the pane and stay in resize mode until Escape or Enter. `$` / `,` / `<` rename
  the session / tab / pane. `ctrl+h`/`j`/`k`/`l` move the pane to that side,
  `{`/`}` swap it with the previous/next pane, `!` moves it to a new tab and `m`
  to a tab you pick. `.` moves the current tab to a position you type. `r`
  reloads the config.
  Press `ctrl+a` twice to send it to the terminal.
- **Worktrees** under `ctrl+a`: `w` new worktree session, `v` review session,
  `x` remove the worktree. Worktrees go in `~/.worktrees/<project>/`.

## Installation

Clone the repository and symlink the config from the repo root:

```bash
ln -sf "$PWD/nvim" ~/.config/nvim
ln -sf "$PWD/rex" ~/.config/rex
```

Neovim fetches plugins on first launch.
