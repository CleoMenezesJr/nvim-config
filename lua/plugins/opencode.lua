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
