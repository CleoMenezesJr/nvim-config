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
  win = { position = "right", width = 0.35, enter = false },
}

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
