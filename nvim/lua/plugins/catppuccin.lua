vim.pack.add { { src = 'https://github.com/catppuccin/nvim', name = 'catppuccin' } }

require('catppuccin').setup {
  auto_integrations = true,
  transparent_background = true,
  integrations = {
    aerial = true,
    alpha = true,
    fzf = true,
    gitsigns = true,
    markview = true,
    mason = true,
    mini = {
      enabled = true,
    },
  },
  background = {
    dark = 'macchiato',
    light = 'latte',
  },
}

vim.cmd.colorscheme 'catppuccin'
