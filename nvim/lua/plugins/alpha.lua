vim.pack.add { 'https://github.com/goolord/alpha-nvim' }

local alpha = require 'alpha'
local dashboard = require 'alpha.themes.dashboard'

local function footer()
  local version = vim.version()
  local nvim_version_info = '  v' .. version.major .. '.' .. version.minor .. '.' .. version.patch

  return nvim_version_info
end

local logo = [[
  ███╗   ██╗███████╗ ██████╗ ██╗   ██╗██╗███╗   ███╗
  ████╗  ██║██╔════╝██╔═══██╗██║   ██║██║████╗ ████║
  ██╔██╗ ██║█████╗  ██║   ██║██║   ██║██║██╔████╔██║
  ██║╚██╗██║██╔══╝  ██║   ██║╚██╗ ██╔╝██║██║╚██╔╝██║
  ██║ ╚████║███████╗╚██████╔╝ ╚████╔╝ ██║██║ ╚═╝ ██║
  ╚═╝  ╚═══╝╚══════╝ ╚═════╝   ╚═══╝  ╚═╝╚═╝     ╚═╝
]]

dashboard.section.header.val = vim.split(logo, '\n')

dashboard.section.buttons.val = {
  dashboard.button('.', '  Recent Files', ':FzfLua oldfiles<CR>'),
  dashboard.button('e', '  New File', ':ene <BAR> startinsert<CR>'),
  dashboard.button('f', '  Search File', ':FzfLua files<CR>'),
  dashboard.button('g', '  Search by Grep', ':FzfLua live_grep<CR>'),
  dashboard.button('m', '  Mason', ':Mason<CR>'),
  dashboard.button('c', '  Neovim Config', ':FzfLua files follow=true cwd=' .. vim.fn.stdpath 'config' .. '<CR>'),
  dashboard.button('?', '  Keymaps', ':FzfLua keymaps<CR>'),
  dashboard.button('u', '  Update Plugins', ':lua vim.pack.update()<CR>'),
  dashboard.button('q', '  Quit', ':qa<CR>'),
}

dashboard.section.footer.val = footer()
alpha.setup(dashboard.opts)
vim.cmd [[ autocmd FileType alpha setlocal nofoldenable ]]
