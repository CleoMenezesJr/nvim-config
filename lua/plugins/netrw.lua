-- ============================================================================
-- FILE BROWSERS
-- ============================================================================
-- Nvim 0.13 has two directory browsers, each used for its own job:
--   • netrw: the tree sidebar opened with <leader>e (:Lexplore)
--   • dir:   the builtin listing shown when a directory is edited (`nvim .`, `:e dir`)
-- File operations (create, rename, delete) live in mini.files (`-`).

-- ----------------------------------------------------------------------------
-- netrw: tree sidebar
-- ----------------------------------------------------------------------------
vim.g.netrw_banner = 0                  -- hide the top banner
vim.g.netrw_liststyle = 3               -- treeview
vim.g.netrw_winsize = 20                -- fix the left split width
vim.g.netrw_browse_split = 4            -- open files in previous window
vim.g.netrw_altfile = 1                 -- keep the alternative file correct
vim.g.netrw_hide = 0                    -- show all files
vim.g.netrw_keepdir = 1                 -- browsing doesn't change the cwd (git statusline, pickers, Claude)
vim.g.netrw_sort_sequence = [[[\/]$,*]] -- Show directories first (sorting)
vim.g.netrw_sizestyle = "H"             -- Human-readable files sizes

-- Toggle the sidebar, pinned so :only and friends leave it open.
vim.keymap.set("n", "<leader>e", function()
  vim.cmd.Lexplore()
  local lexbuf = vim.t.netrw_lexbufnr
  local win = lexbuf and vim.fn.bufwinid(lexbuf) or -1
  if win ~= -1 then vim.wo[win].winpinned = true end
end, { silent = true, desc = "File tree (netrw)" })

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("netrw-sidebar", { clear = true }),
  pattern = "netrw",
  callback = function(ev)
    -- netrw's built-in `%` opens new files in the netrw window instead of
    -- respecting `netrw_browse_split`. Override it to open in the previous window.
    -- A name ending in "/" creates a directory instead.
    vim.keymap.set("n", "%", function()
      local dir = vim.b.netrw_curdir or vim.fn.getcwd()
      vim.ui.input({ prompt = "New file (end with / for a directory): " }, function(fname)
        if not fname or fname == "" then return end
        local path = vim.fs.joinpath(dir, fname)

        if vim.uv.fs_stat(path) then
          vim.notify("Already exists: " .. fname, vim.log.levels.WARN)
          return
        end

        if fname:match("/$") then
          local ok, err = pcall(vim.fs.mkdir, path, { parents = true })
          if not ok then
            vim.notify("Failed to create: " .. fname .. "\n" .. tostring(err), vim.log.levels.ERROR)
            return
          end
          vim.cmd("edit") -- refresh the listing
          return
        end

        pcall(vim.fs.mkdir, vim.fs.dirname(path), { parents = true })
        local f = io.open(path, "w")
        if not f then
          vim.notify("Failed to create: " .. fname, vim.log.levels.ERROR)
          return
        end
        f:close()

        if vim.fn.winnr("#") ~= 0 then vim.cmd("wincmd p") end
        vim.cmd.edit(vim.fn.fnameescape(path))
      end)
    end, { buf = ev.buf, silent = true, desc = "Create file in previous window" })
  end,
})

-- ----------------------------------------------------------------------------
-- dir: builtin directory listing (:h dir)
-- ----------------------------------------------------------------------------
local dir_ns = vim.api.nvim_create_namespace("user.dir.decorate")

vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("dir-listing", { clear = true }),
  pattern = "DirReadPost",
  callback = function(ev)
    local buf = ev.buf
    local root = vim.api.nvim_buf_get_name(buf)
    local names = vim.api.nvim_buf_get_lines(buf, 0, -1, true)

    -- Directories first, then files; each group alphabetical (case-insensitive).
    table.sort(names, function(a, b)
      local da, db = a:sub(-1) == "/", b:sub(-1) == "/"
      if da ~= db then return da end
      return a:lower() < b:lower()
    end)
    vim.api.nvim_buf_set_lines(buf, 0, -1, true, names)

    -- Icons before each entry and, for symbolic links, where they point.
    vim.api.nvim_buf_clear_namespace(buf, dir_ns, 0, -1)
    local ok, devicons = pcall(require, "nvim-web-devicons")
    for row, name in ipairs(names) do
      local is_dir = name:sub(-1) == "/"
      local base = is_dir and name:sub(1, -2) or name
      local icon, hl
      if is_dir then
        icon, hl = "󰉋", "Directory"
      elseif ok then
        icon, hl = devicons.get_icon(base, nil, { default = true })
      end
      if icon then
        vim.api.nvim_buf_set_extmark(buf, dir_ns, row - 1, 0, {
          virt_text = { { icon .. " ", hl } },
          virt_text_pos = "inline",
        })
      end
      local path = vim.fs.joinpath(root, base)
      local stat = vim.uv.fs_lstat(path)
      if stat and stat.type == "link" then
        vim.api.nvim_buf_set_extmark(buf, dir_ns, row - 1, 0, {
          virt_text = { { "→ " .. (vim.uv.fs_readlink(path) or "?"), "Dimmed" } },
          virt_text_pos = "eol",
        })
      end
    end
  end,
})
