-- ============================================================================
-- OPTIONS
-- ============================================================================

-- Basic settings
vim.opt.number = true          -- Line numbers
vim.opt.relativenumber = false -- Relative line numbers
vim.opt.cursorline = true      -- Highlight current line
vim.opt.wrap = true            -- Wrap lines
vim.opt.scrolloff = 10         -- Keep 10 lines above/below cursor
vim.opt.sidescrolloff = 8      -- Keep 8 columns left/right of cursor
vim.opt.scrolloffpad = 1       -- Keep scrolloff (cursor away from the edge) at the end of the file too
vim.g.have_nerd_font = true    -- Make Nerd Font aware

-- -- Key mappings
vim.g.mapleader = " "      -- Set leader key to space
vim.g.maplocalleader = " " -- Set local leader key (NEW)

-- Indentation
vim.opt.tabstop = 2        -- Tab width
vim.opt.shiftwidth = 2     -- Indent width
vim.opt.softtabstop = 2    -- Soft tab stop
vim.opt.expandtab = true   -- Use spaces instead of tabs
vim.opt.smartindent = true -- Smart auto-indenting
vim.opt.autoindent = true  -- Copy indent from current line
vim.o.breakindent = true   -- Enable break indent

-- Whitespace characters
vim.o.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }

-- Search settings
vim.opt.ignorecase = true -- Case insensitive search
vim.opt.smartcase = true  -- Case sensitive if uppercase in search
vim.opt.hlsearch = true   -- Highlight search results
vim.opt.incsearch = true  -- Show matches as you type
-- vim.o.inccommand = 'split' -- Show search and change in split view

-- Visual settings
vim.opt.termguicolors = true                      -- Enable 24-bit colors
vim.opt.signcolumn = "yes"                        -- Always show sign column
vim.opt.colorcolumn = "150"                       -- Show column at 100 characters
vim.opt.showmatch = true                          -- Highlight matching brackets
vim.opt.matchtime = 10                            -- How long to show matching bracket
vim.opt.cmdheight = 1                             -- Command line height
vim.opt.showmode = false                          -- Don't show mode in command line
vim.opt.pumheight = 10                            -- Popup menu height
vim.opt.pumblend = 10                             -- Popup menu transparency
vim.opt.winblend = 0                              -- Floating window transparency
vim.opt.conceallevel = 0                          -- Don't hide markup
vim.opt.concealcursor = ""                        -- Don't hide cursor line markup
vim.opt.synmaxcol = 300                           -- Syntax highlighting limit
vim.opt.winborder = 'rounded'                     -- Set the default border for all floating windows
vim.opt.pumborder = 'rounded'                     -- Same border for the completion popup menu
vim.opt.pummaxwidth = 60                          -- Keep the completion popup menu from getting too wide
vim.opt.previewpopup = 'border:rounded'           -- Preview window (:pedit, :ptag, ...) as a float
vim.opt.shortmess:append('u')                     -- No undo/redo messages

-- Performance improvements
vim.opt.redrawtime = 4000
vim.opt.maxmempattern = 20000

-- File handling
vim.opt.swapfile = false -- Don't create swap files
vim.opt.shell = "bash"   -- Use bash as the default shell
vim.opt.undofile = true  -- Persistent undo
vim.opt.updatetime = 300 -- Faster completion
vim.opt.timeoutlen = 500 -- Key timeout duration
vim.opt.ttimeoutlen = 0  -- Key code timeout
vim.opt.autoread = true  -- Auto reload files changed outside vim

-- Behavior settings
vim.opt.backspace = "indent,eol,start" -- Better backspace behavior
vim.opt.iskeyword:append("-")          -- Treat dash as part of word
vim.opt.path:append("**")              -- include subdirectories in search
vim.opt.mouse = "a"                    -- Enable mouse support
vim.opt.clipboard = "unnamedplus"      -- Use system clipboard
vim.o.confirm = true                   -- Prevent make quit without save

-- UI2: no more press Enter
-- timeout/maxheight moved from the ui2 config into 'messagesopt'
vim.opt.messagesopt = "hit-enter,history:500,progress:c,timeout:4000,maxheight:50"
require("vim._core.ui2").enable {
  enable = true,
  msg = { -- Options related to the message module.
    ---@type 'cmd'|'msg' Default message target, either in the
    ---cmdline or in a separate ephemeral message window.
    ---@type string|table<string, 'cmd'|'msg'|'pager'> Default message target
    ---or table mapping |ui-messages| kinds and triggers to a target.
    targets = "cmd",
    dialog = {        -- Options related to dialog window.
      height = 0.5,   -- Maximum height.
    },
    msg = {           -- Options related to msg window.
      height = 0.5,   -- Maximum height.
    },
    pager = {         -- Options related to message window.
      height = 0.5,   -- Maximum height.
    },
  },
}

-- Cursor settings
vim.opt.guicursor =
"n-v-c:block,i-ci-ve-t:ver25,r-cr:hor20,o:hor50,a:blinkwait700-blinkoff400-blinkon250-Cursor/lCursor,sm:block-blinkwait175-blinkoff150-blinkon175"


-- Folding settings
vim.opt.foldmethod = "expr"                          -- Use expression for folding
vim.opt.foldexpr = "v:lua.vim.treesitter.foldexpr()" -- Use treesitter for folding
vim.opt.foldlevel = 99                               -- Start with all folds open
vim.opt.foldtext = ""                                -- Closed folds keep their syntax highlighting
-- LSP folding ranges replace the treesitter folds when the server provides them (lspconfig.lua)

-- Split behavior
vim.opt.splitbelow = true -- Horizontal splits go below
vim.opt.splitright = true -- Vertical splits go right

-- CLIs installed by their native installers live outside the Flatpak's PATH:
-- claude in ~/.local/bin, opencode in ~/.opencode/bin. claudecode.nvim and
-- opencode.nvim launch them by name, and only CLIs they launch connect back to
-- Neovim (diff view, buffer reload). Appended so they never shadow Flatpak tools.
for _, dir in ipairs({ vim.fn.expand("~/.local/bin"), vim.fn.expand("~/.opencode/bin") }) do
  if vim.fn.isdirectory(dir) == 1 and not vim.list_contains(vim.split(vim.env.PATH, ":"), dir) then
    vim.env.PATH = vim.env.PATH .. ":" .. dir
  end
end

-- ============================================================================
-- IMPORTS
-- ============================================================================

require('config.keymap')
require('config.autocmd')
require('config.uncrustify')
require('config.pack-lock') -- must run before any vim.pack.add()
require('config.agent_follow')

require('plugins.theme')
require('plugins.netrw')
require('plugins.statusline')
require('plugins.lazydev')
require('plugins.mason') -- before treesitter: provides the tree-sitter CLI
require('plugins.nvim-treesitter')
require('plugins.mini')
require('plugins.lspconfig')
require('plugins.gitsigns')
require('plugins.snacks')
require('plugins.claudecode')
require('plugins.opencode')
