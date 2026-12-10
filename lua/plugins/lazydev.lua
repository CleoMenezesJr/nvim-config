vim.pack.add({
  "https://github.com/folke/lazydev.nvim"
})

-- Configures lua_ls for Neovim config/plugin development. One setup call is
-- enough: lazydev hooks into lua_ls itself when it attaches to Lua buffers.
require("lazydev").setup()
