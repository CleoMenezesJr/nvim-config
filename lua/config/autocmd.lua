-- ============================================================================
-- AUTO COMMANDS
-- ============================================================================

-- Highlight the text that was yanked (copied) or put (pasted)
vim.api.nvim_create_autocmd({ 'TextYankPost', 'TextPutPost' }, {
  desc = 'Highlight yanked or put text',
  group = vim.api.nvim_create_augroup('highlight-yank', { clear = true }),
  callback = function()
    vim.hl.hl_op()
  end,
})

-- Restore cursor to file position in previous editing session
vim.api.nvim_create_autocmd("BufReadPost", {
  callback = function(args)
    local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
    local line_count = vim.api.nvim_buf_line_count(args.buf)
    if mark[1] > 0 and mark[1] <= line_count then
      local win = vim.fn.bufwinid(args.buf)
      if win == -1 then return end
      vim.api.nvim_win_set_cursor(win, mark)
      -- defer centering slightly so it's applied after render. No `normal! zz`: it
      -- fails when focus is in a terminal (e.g. a diff opened while in Claude).
      vim.schedule(function()
        if not vim.api.nvim_win_is_valid(win) then return end
        vim.api.nvim_win_call(win, function()
          local top = mark[1] - math.floor(vim.api.nvim_win_get_height(win) / 2)
          vim.fn.winrestview({ topline = math.max(1, top) })
        end)
      end)
    end
  end,
})

-- Open help in vertical split
vim.api.nvim_create_autocmd("FileType", {
  pattern = "help",
  command = "wincmd L",
})

-- Auto resize splits when the terminal's window is resized
vim.api.nvim_create_autocmd("VimResized", {
  command = "wincmd =",
})

-- No auto continue comments on new line
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("no_auto_comment", {}),
  callback = function()
    vim.opt_local.formatoptions:remove({ "c", "r", "o" })
  end,
})

-- Show cursorline only in active window
vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, {
  group = vim.api.nvim_create_augroup("active_cursorline", { clear = true }),
  callback = function() vim.opt_local.cursorline = true end,
})

vim.api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, {
  group = "active_cursorline",
  callback = function() vim.opt_local.cursorline = false end,
})

-- Format on save, with every attached client that can format the buffer.
-- One BufWritePre per buffer; the group is created once so attaching a client to
-- another buffer doesn't wipe the autocmds of the previous ones.
local format_group = vim.api.nvim_create_augroup("AutoFormatting", { clear = true })
vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("lsp", { clear = true }),
  callback = function(args)
    vim.api.nvim_clear_autocmds({ group = format_group, buffer = args.buf })
    vim.api.nvim_create_autocmd("BufWritePre", {
      buffer = args.buf,
      group = format_group,
      callback = function()
        if #vim.lsp.get_clients({ bufnr = args.buf, method = "textDocument/formatting" }) > 0 then
          vim.lsp.buf.format({ bufnr = args.buf, async = false })
        end
      end,
    })
  end
})

local augroup = vim.api.nvim_create_augroup("UserConfig", { clear = true })

-- Auto-close terminal when process exits
vim.api.nvim_create_autocmd("TermClose", {
  group = augroup,
  callback = function()
    if vim.v.event.status == 0 then
      vim.api.nvim_buf_delete(0, {})
    end
  end,
})

-- Kill claude/opencode processes on exit to prevent orphaned background processes
vim.api.nvim_create_autocmd("VimLeavePre", {
  group = augroup,
  callback = function()
    -- Stop terminal jobs running claude or opencode
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].buftype == "terminal" then
        local name = vim.api.nvim_buf_get_name(buf)
        if name:find("claude") or name:find("opencode") then
          local job_id = vim.b[buf].terminal_job_id
          if job_id then
            vim.fn.jobstop(job_id)
          end
        end
      end
    end
  end,
})

-- Always start in insert mode when focusing the claude/opencode terminal
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "FocusGained" }, {
  group = augroup,
  pattern = "term://*",
  callback = function(ev)
    local name = vim.api.nvim_buf_get_name(ev.buf)
    if not (name:find("claude") or name:find("opencode")) then return end
    -- defer: the window switch may still be in progress
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == ev.buf and vim.api.nvim_get_mode().mode ~= "t" then
        vim.cmd.startinsert()
      end
    end)
  end,
})

-- 'scrolloffpad' (init.lua) pushes the end of the buffer to the middle of the window
-- as soon as a terminal leaves insert mode, leaving it half empty
vim.api.nvim_create_autocmd({ "TermOpen", "BufWinEnter" }, {
  group = augroup,
  pattern = "term://*",
  callback = function(ev)
    for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
      vim.wo[win][0].scrolloffpad = 0
    end
  end,
})

-- Scrolling the claude/opencode terminal with the mouse leaves insert mode (that is how
-- its history is read). Go back to it once scrolled down to the end again.
local wheel_down = vim.keycode("<ScrollWheelDown>")
vim.on_key(function(key, typed)
  if key ~= wheel_down and typed ~= wheel_down then return end
  vim.schedule(function()
    if vim.api.nvim_get_mode().mode ~= "nt" then return end
    local name = vim.api.nvim_buf_get_name(0)
    if not (name:find("claude") or name:find("opencode")) then return end
    if vim.fn.line("w$") == vim.fn.line("$") then vim.cmd.startinsert() end
  end)
end, vim.api.nvim_create_namespace("terminal_wheel"))

-- Auto-update plugins on startup at most once every 12 hours; ask to restart if any were updated
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    vim.schedule(function()
      -- Check if 12 hours have passed since the last update
      local stamp_path = vim.fn.stdpath("cache") .. "/pack_last_update"
      local INTERVAL = 12 * 60 * 60 -- 12 hours in seconds
      local now = os.time()
      local f = io.open(stamp_path, "r")
      if f then
        local last = tonumber(f:read("*a")) or 0
        f:close()
        if now - last < INTERVAL then
          return -- Not enough time has passed; skip update
        end
      end

      -- Pull new commits from the remote first so the lockfile commit made
      -- after the update doesn't diverge from it
      require("config.pack-lock").sync_before_update(function(ok)
        if not ok then return end
        local updated = {}
        local listener = vim.api.nvim_create_autocmd("PackChanged", {
          callback = function(ev)
            if ev.data.kind == "update" then
              updated[#updated + 1] = ev.data.spec.name
            end
          end,
        })
        vim.pack.update(nil, { force = true })
        pcall(vim.api.nvim_del_autocmd, listener)
        -- vim.pack progress reports are vim.schedule_wrap'd, so defer until
        -- after those callbacks drain from the queue
        vim.schedule(function()
          -- Record the timestamp of this update check
          local sf = io.open(stamp_path, "w")
          if sf then
            sf:write(tostring(now))
            sf:close()
          end
          vim.cmd("echo ''")
          if #updated > 0 then
            local choice = vim.fn.confirm(
              ("Updated: %s\n\nRestart Neovim?"):format(table.concat(updated, ", ")),
              "&Yes\n&No",
              2
            )
            if choice == 1 then
              -- Plain :qall fails on modified buffers or running terminal
              -- jobs; let the user save/discard instead of erroring out
              local ok, err = pcall(vim.cmd, [[restart +confirm\ qall]])
              if not ok then
                vim.notify(
                  "Restart cancelled: " .. tostring(err):gsub("^.-E5201: ", ""),
                  vim.log.levels.WARN
                )
              end
            end
          else
            vim.notify("All plugins up to date", vim.log.levels.INFO)
          end
        end)
      end)
    end)
  end,
})
