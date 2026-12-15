-- REQUIRES (manual): opencode CLI installed with its native installer
-- (binary at ~/.opencode/bin/opencode, added to PATH in init.lua)
-- OpenCode V2 registers its background service in
-- $XDG_STATE_HOME/opencode/service.json, so opencode.nvim discovers it
-- directly -- no `--port` flag or lsof shim is needed.
vim.pack.add({
  { src = "https://github.com/nickjvandyke/opencode.nvim" },
})

local opencode_cmd = "opencode"
local opencode_term_opts = {
  -- enter: toggle/open focuses the terminal (insert via snacks start_insert
  -- and the term://* autocmd in config/autocmd.lua, like Claude Code).
  -- stack=false: don't stack below another right terminal (e.g. Claude) --
  -- Snacks would split the column horizontally and halve the height.
  win = { position = "right", width = 0.35, enter = true, stack = false },
}

-- Snacks equalizes same-position split windows on show: with Claude and
-- OpenCode both on the right it resizes the OpenCode window to half height.
-- After the window is (re)created, restore full height and give its
-- snacks_win marker a distinct position so a later Claude show won't
-- equalize it again.
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "BufWinEnter", "TermOpen" }, {
  group = vim.api.nvim_create_augroup("opencode_term_layout", { clear = true }),
  pattern = "term://*",
  callback = function(ev)
    if not vim.api.nvim_buf_get_name(ev.buf):find("opencode") then return end
    local created = ev.event == "BufWinEnter" or ev.event == "TermOpen"
    vim.defer_fn(function()
      if not vim.api.nvim_buf_is_valid(ev.buf) then return end
      local win = vim.fn.bufwinid(ev.buf)
      if win == -1 then return end
      if vim.api.nvim_win_get_config(win).relative ~= "" then return end -- floating: leave alone
      local sw = vim.w[win].snacks_win
      if created and sw then
        sw.position = "right_opencode"
        vim.w[win].snacks_win = sw
      end
      if sw or created then
        vim.api.nvim_win_set_height(win, vim.o.lines) -- full height for the sidebar
        if created then
          vim.api.nvim_win_set_width(win, math.floor(vim.o.columns * opencode_term_opts.win.width))
        end
      end
    end, 0)
  end,
})

---@type opencode.Opts
vim.g.opencode_opts = {
  server = {
    start = function()
      require("snacks.terminal").open(opencode_cmd, opencode_term_opts)
    end,
  },
}

-- Sidebar toggle (mirrors <leader>ak for claudecode)
vim.keymap.set({ "n", "t" }, "<leader>aot", function()
  require("snacks.terminal").toggle(opencode_cmd, opencode_term_opts)
end, { desc = "OpenCode toggle" })

vim.keymap.set({ "n", "x" }, "<leader>aoa", function() require("opencode").ask("@this: ") end,
  { desc = "OpenCode ask" })
vim.keymap.set({ "n", "x" }, "<leader>aos", function() require("opencode").select() end,
  { desc = "OpenCode select" })
vim.keymap.set("n", "<leader>aoA", function() require("opencode").prompt("@buffer ") end,
  { desc = "OpenCode add current file" })
vim.keymap.set({ "n", "x" }, "aggo", function() return require("opencode").operator("@this ") end,
  { desc = "Append range to OpenCode", expr = true })

-- The edit diff opens in a new tab, away from the opencode sidebar. Show the
-- opencode terminal in that tab too and focus it, so the edit can be answered
-- in the TUI while the diff stays visible (the tab closes once it is answered).
vim.api.nvim_create_autocmd("User", {
  pattern = "OpencodeEvent:permission.asked",
  callback = function()
    vim.schedule(function()
      if not vim.wo.diff then return end -- no diff tab was opened for this request
      local term = require("snacks.terminal").get(opencode_cmd, vim.tbl_extend("force", opencode_term_opts, { create = false }))
      if not (term and term.buf and vim.api.nvim_buf_is_valid(term.buf)) then return end
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_buf(win) == term.buf then
          return vim.api.nvim_set_current_win(win)
        end
      end
      vim.cmd("botright vsplit")
      vim.api.nvim_win_set_buf(0, term.buf)
      vim.api.nvim_win_resize(0, math.floor(vim.o.columns * opencode_term_opts.win.width), -1)
    end)
  end,
})
