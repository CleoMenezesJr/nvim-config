-- Cursor trail. Skipped only when running in Ghostty with a cursor shader set in
-- Ghostty's config (custom-shader), so the two trails never draw at once and
-- there is always one of them.
local function ghostty_has_shader()
  if vim.env.TERM_PROGRAM ~= "ghostty" and vim.env.TERM ~= "xterm-ghostty" then return false end
  local dir = vim.fn.expand("~/.config") .. "/ghostty"
  for _, name in ipairs({ "config", "config.ghostty" }) do
    local path = dir .. "/" .. name
    if vim.fn.filereadable(path) == 1 then
      for _, line in ipairs(vim.fn.readfile(path)) do
        if line:match("^%s*custom%-shader%s*=%s*%S") then return true end
      end
    end
  end
  return false
end

local skip = ghostty_has_shader()
vim.pack.add({ "https://github.com/sphamba/smear-cursor.nvim" }, { load = not skip })
if skip then return end

require('smear_cursor').setup()
