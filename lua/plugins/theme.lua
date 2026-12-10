-- Follow the system light/dark preference.
--
-- 'background' is the single switch: catppuccin has both variants and is reloaded
-- when it changes, and Neovim's :terminal reports it to the programs running inside
-- (OSC 11 replies and DEC 2031 theme notifications), so Claude Code (theme "auto")
-- and opencode switch along with it.
--
-- The preference is read from the XDG desktop portal over D-Bus, which also works
-- from inside the Flatpak, instead of relying on the host terminal to report it.

local group = vim.api.nvim_create_augroup("SystemTheme", { clear = true })

-- Keep the terminal's own background (transparency) on every colorscheme load.
vim.api.nvim_create_autocmd("ColorScheme", {
  group = group,
  callback = function()
    local normal = vim.api.nvim_get_hl(0, { name = "Normal" })
    normal.bg = nil -- drop only the background; nvim_set_hl replaces the whole group
    vim.api.nvim_set_hl(0, "Normal", normal)
  end,
})

local portal = {
  "--session", "--dest", "org.freedesktop.portal.Desktop",
  "--object-path", "/org/freedesktop/portal/desktop",
}

---@param value string? portal color-scheme: 1 = prefer dark, 2 = prefer light, 0 = no preference
local function apply(value)
  local bg = ({ ["1"] = "dark", ["2"] = "light" })[value]
  if bg and vim.o.background ~= bg then
    vim.o.background = bg
  end
end

if vim.fn.executable("gdbus") == 1 then
  -- Initial value, before the first redraw, so there is no flash of the wrong theme.
  local ok, res = pcall(function()
    return vim.system(vim.list_extend({ "gdbus", "call" }, vim.list_extend(vim.deepcopy(portal), {
      "--method", "org.freedesktop.portal.Settings.ReadOne",
      "org.freedesktop.appearance", "color-scheme",
    })), { text = true }):wait(500)
  end)
  if ok and res.code == 0 then
    apply(res.stdout:match("uint32 (%d)"))
  end

  -- Live changes.
  local monitor = vim.system(vim.list_extend({ "gdbus", "monitor" }, vim.deepcopy(portal)), {
    text = true,
    stdout = function(_, data)
      for line in vim.gsplit(data or "", "\n") do
        local value = line:match("SettingChanged %('org%.freedesktop%.appearance', 'color%-scheme', <uint32 (%d)>%)")
        if value then vim.schedule(function() apply(value) end) end
      end
    end,
  })
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function() pcall(monitor.kill, monitor, "sigterm") end,
  })
end

vim.cmd.colorscheme("catppuccin")
