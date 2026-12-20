vim.pack.add({
  "https://github.com/nvim-tree/nvim-web-devicons",
  "https://github.com/nvim-mini/mini.files",
  "https://github.com/nvim-mini/mini.clue",
  "https://github.com/nvim-mini/mini.pairs",
  "https://github.com/nvim-mini/mini.map"
})

-- ============================================================================
-- MINI FILES
-- ============================================================================

require('mini.files').setup({
  options = {
    permanent_delete = false,         -- deleted entries go to mini.files' trash
    use_as_default_explorer = false,  -- directories open in the builtin `dir` browser
  },
})

vim.keymap.set("n", "-", "<CMD>lua MiniFiles.open()<CR>", { desc = "Open Files" })

-- ============================================================================
-- MINI PAIRS
-- ============================================================================

require('mini.pairs').setup()

-- <CR> never accepts a completion, only <C-y> does: close the menu, keep what was
-- typed and break the line (through mini.pairs, so {|} still expands)
vim.keymap.set('i', '<CR>', function()
  local close_menu = vim.fn.pumvisible() == 1 and vim.keycode('<C-e>') or ''
  return close_menu .. MiniPairs.cr()
end, { expr = true, replace_keycodes = false, desc = 'New line' })

-- ============================================================================
-- MINI MAP
-- ============================================================================

require('mini.map').setup()

-- The map sits on the right edge of the active file's window and follows the focus
-- between splits. It is hidden while a terminal or another special window is active;
-- floating windows (pickers, hovers, the map itself) leave it where it was.
local function is_float(win)
  return vim.api.nvim_win_get_config(win).relative ~= ""
end

local map_anchor -- window the map is attached to

-- mini.map only knows how to stick to the editor's edge, and goes back there on
-- every refresh, so move it to the window right after
local refresh = MiniMap.refresh
MiniMap.refresh = function(...)
  refresh(...)
  local map = MiniMap.current.win_data[vim.api.nvim_get_current_tabpage()]
  if not (map and vim.api.nvim_win_is_valid(map)) then return end
  if not (map_anchor and vim.api.nvim_win_is_valid(map_anchor)) then return end
  vim.api.nvim_win_set_config(map, {
    relative = "win",
    win = map_anchor,
    anchor = "NE",
    row = 0,
    col = vim.api.nvim_win_get_width(map_anchor),
    height = vim.api.nvim_win_get_height(map_anchor),
  })
end

-- Whether any line on screen in `win` reaches the columns the map covers, counting
-- inline virtual text (inlay hints) and end-of-line virtual text (diagnostics)
local function covers_code(win)
  local info = vim.fn.getwininfo(win)[1]
  local buf = info.bufnr
  local free = info.width - info.textoff - MiniMap.config.window.width
  return vim.api.nvim_win_call(win, function()
    local leftcol = vim.fn.winsaveview().leftcol
    local lnum = info.topline
    while lnum <= info.botline do
      local width
      local fold_end = vim.fn.foldclosedend(lnum)
      if fold_end ~= -1 then
        width = vim.fn.strdisplaywidth(vim.fn.foldtextresult(lnum))
      else
        width = vim.fn.virtcol({ lnum, "$" }) - 1 -- includes inline virtual text
        local marks = vim.api.nvim_buf_get_extmarks(buf, -1, { lnum - 1, 0 }, { lnum - 1, -1 },
          { details = true })
        for _, mark in ipairs(marks) do
          local d = mark[4]
          if d.virt_text and d.virt_text_pos == "eol" then
            for _, chunk in ipairs(d.virt_text) do
              width = width + vim.fn.strdisplaywidth(chunk[1])
            end
          end
        end
        width = width - leftcol
      end
      if width > free then return true end
      lnum = fold_end ~= -1 and fold_end + 1 or lnum + 1
    end
    return false
  end)
end

-- Show the map on the active file's window, unless it would cover code there
local function update()
  local win = vim.api.nvim_get_current_win()
  if is_float(win) then return end
  local is_file = vim.bo.buftype == "" or vim.bo.buftype == "help"
  if is_file and not vim.b.minimap_disable and not covers_code(win) then
    map_anchor = win
    MiniMap.open() -- only refreshes when already open
  else
    MiniMap.close()
  end
end

local group = vim.api.nvim_create_augroup("MiniMapFollow", { clear = true })

vim.api.nvim_create_autocmd({ "VimEnter", "WinEnter", "BufEnter", "TermOpen", "WinResized" }, {
  group = group,
  -- Scheduled: a terminal's window is entered before its buffer becomes a terminal
  callback = vim.schedule_wrap(update),
})

-- Recheck when what's on screen changes; debounced, as these fire on every key
local timer = assert(vim.uv.new_timer())
vim.api.nvim_create_autocmd({ "WinScrolled", "TextChanged", "TextChangedI", "DiagnosticChanged", "LspNotify" }, {
  group = group,
  callback = function()
    timer:start(100, 0, vim.schedule_wrap(update))
  end,
})

-- ============================================================================
-- MINI CLUE
-- ============================================================================

local miniclue = require('mini.clue')
require('mini.clue').setup({
  triggers = {
    -- Leader triggers
    { mode = 'n', keys = '<Leader>' },
    { mode = 'x', keys = '<Leader>' },

    -- Built-in completion
    { mode = 'i', keys = '<C-x>' },

    -- `g` key
    { mode = 'n', keys = 'g' },
    { mode = 'x', keys = 'g' },

    -- Marks
    { mode = 'n', keys = "'" },
    { mode = 'n', keys = '`' },
    { mode = 'x', keys = "'" },
    { mode = 'x', keys = '`' },

    -- Registers
    { mode = 'n', keys = '"' },
    { mode = 'x', keys = '"' },
    { mode = 'i', keys = '<C-r>' },
    { mode = 'c', keys = '<C-r>' },

    -- Window commands
    { mode = 'n', keys = '<C-w>' },

    -- `z` key
    { mode = 'n', keys = 'z' },
    { mode = 'x', keys = 'z' },
  },

  clues = {
    -- Enhance this by adding descriptions for <Leader> mapping groups
    miniclue.gen_clues.builtin_completion(),
    miniclue.gen_clues.g(),
    miniclue.gen_clues.marks(),
    miniclue.gen_clues.registers(),
    miniclue.gen_clues.windows(),
    miniclue.gen_clues.z(),
  },

  window = {
    delay = 500,
  },
})


-- vim.api.nvim_create_autocmd('User', {
--   pattern = 'MiniFilesWindowOpen',
--   callback = function(args)
--     local win_id = args.data.win_id
--
--     -- Customize window-local settings
--     -- vim.wo[win_id].winblend = 50
--     local config = vim.api.nvim_win_get_config(win_id)
--     config.border = 'none'
--     vim.api.nvim_win_set_config(win_id, config)
--   end,
-- })
