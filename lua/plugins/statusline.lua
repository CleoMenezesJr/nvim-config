local pms = vim.api.nvim_get_hl(0, { name = "PmenuSel", link = false })
local dir = vim.api.nvim_get_hl(0, { name = "Directory", link = false })
local vis = vim.api.nvim_get_hl(0, { name = "Visual", link = false })
local cur_lin = vim.api.nvim_get_hl(0, { name = "DiagnosticInfo", link = false })
vim.api.nvim_set_hl(0, "StlMode", { fg = pms.fg, bg = vis.bg })
vim.api.nvim_set_hl(0, "StlGit", { fg = dir.fg, bg = pms.bg })
vim.api.nvim_set_hl(0, "StlWorkspace", { fg = dir.fg, bg = cur_lin.bg })

local modes = {
  n = "NORMAL",
  i = "INSERT",
  v = "VISUAL",
  V = "V-LINE",
  ["\22"] = "V-BLOCK",
  c = "COMMAND",
  t = "TERMINAL",
  R = "REPLACE",
  s = "SELECT",
  S = "S-LINE",
  ["\19"] = "S-BLOCK",
}


local lsp_progress = ""
-- `title` only comes with "begin" and `percentage` is optional in every message,
-- so keep each task's title by token and show the percentage only when sent.
local progress_titles = {}
vim.api.nvim_create_autocmd("LspProgress", {
  callback = function(ev)
    local params = ev.data.params
    local value = params.value
    local key = ev.data.client_id .. ":" .. tostring(params.token)
    if value.kind == "end" then
      progress_titles[key] = nil
      lsp_progress = ""
    else
      if value.title then progress_titles[key] = value.title end
      local text = progress_titles[key] or value.message or ""
      if value.percentage then text = text .. " " .. value.percentage .. "%%" end
      lsp_progress = "%#StlWorkspace#  " .. text .. " %*"
    end
    vim.cmd.redrawstatus()
  end,
})

-- Project-wide git status: comes from the repo of the current working
-- directory, so it shows no matter which buffer is focused.
local repo = { branch = nil, ahead = 0, behind = 0 }
local repo_busy = false

local function git(args, on_exit)
  vim.system(vim.list_extend({ "git" }, args), {
    cwd = vim.fn.getcwd(),
    text = true,
    -- never hang waiting for a password/passphrase in the background
    env = { GIT_TERMINAL_PROMPT = "0", GIT_SSH_COMMAND = vim.env.GIT_SSH_COMMAND or "ssh -o BatchMode=yes" },
  }, on_exit)
end

local function refresh_repo()
  if repo_busy then return end
  repo_busy = true
  git({ "status", "--porcelain=v2", "--branch", "--untracked-files=no", "--ignore-submodules" }, function(res)
    local new = { branch = nil, ahead = 0, behind = 0 }
    if res.code == 0 then
      local oid
      for line in res.stdout:gmatch("[^\n]+") do
        oid = line:match("^# branch%.oid (%x+)") or oid
        new.branch = line:match("^# branch%.head (.+)") or new.branch
        local a, b = line:match("^# branch%.ab %+(%d+) %-(%d+)")
        if a then new.ahead, new.behind = tonumber(a), tonumber(b) end
      end
      if new.branch == "(detached)" then new.branch = oid and oid:sub(1, 7) or "HEAD" end
    end
    vim.schedule(function()
      repo_busy = false
      if new.branch ~= repo.branch or new.ahead ~= repo.ahead or new.behind ~= repo.behind then
        repo = new
        vim.cmd.redrawstatus()
      end
    end)
  end)
end

-- Fetch in the background so commits pushed to origin show up as "behind".
local function fetch_repo()
  git({ "fetch", "--quiet", "--no-tags" }, vim.schedule_wrap(refresh_repo))
end

vim.api.nvim_create_autocmd({ "VimEnter", "DirChanged", "FocusGained", "BufWritePost", "TermLeave", "TermClose" }, {
  group = vim.api.nvim_create_augroup("statusline-repo", { clear = true }),
  callback = function(ev)
    refresh_repo()
    if ev.event == "VimEnter" or ev.event == "DirChanged" then fetch_repo() end
  end,
})
assert(vim.uv.new_timer()):start(10000, 10000, vim.schedule_wrap(refresh_repo))   -- local state, cheap
assert(vim.uv.new_timer()):start(300000, 300000, vim.schedule_wrap(fetch_repo))   -- origin, every 5 min

local function get_git()
  local project = ""
  if repo.branch then
    local sync = (repo.ahead > 0 and (" ⇡" .. repo.ahead) or "") .. (repo.behind > 0 and (" ⇣" .. repo.behind) or "")
    project = "%#StlGit#  " .. repo.branch:gsub("%%", "%%%%") .. sync .. " %*"
  end

  -- Per-file: lines added/changed/removed in the current buffer (gitsigns)
  local dict = vim.b.gitsigns_status_dict or {}
  local added = dict.added and dict.added > 0 and ("%#DiagnosticInfo# +" .. dict.added .. "%*") or ""
  local changed = dict.changed and dict.changed > 0 and ("%#DiagnosticWarn# ~" .. dict.changed .. "%*") or ""
  local removed = dict.removed and dict.removed > 0 and ("%#DiagnosticError# -" .. dict.removed .. "%*") or ""

  local diff = added .. changed .. removed
  return project .. diff .. (string.len(diff) > 0 and "  " or " ")
end

-- Diagnostics segment, rendered by the built-in vim.diagnostic.status(), with
-- the sign column icons (vim.diagnostic.config().signs.text, lspconfig.lua)
local hls = { "DiagnosticError", "DiagnosticWarn", "DiagnosticInfo", "DiagnosticHint" }
vim.diagnostic.config({
  status = {
    format = function(counts)
      local signs = vim.diagnostic.config().signs
      local labels = type(signs) == "table" and signs.text or {}
      local parts = {}
      for i = 1, 4 do
        if (counts[i] or 0) > 0 then
          parts[#parts + 1] = "%#" .. hls[i] .. "#" .. (labels[i] or "") .. counts[i] .. "%* "
        end
      end
      return table.concat(parts)
    end,
  },
})

function _G._statusline()
  local mode = " " .. (vim.fn.mode() and modes[vim.fn.mode()] or "")
  local path = ((string.len(vim.b.rel_path or "%f") ~= 0) and " " or "") .. (vim.b.rel_path or "%f")

  local diag = vim.diagnostic.status(0)


  local is_modified = vim.api.nvim_get_option_value("modified", { buf = 0 })
  local modified_icon = is_modified and " " or ""

  -- devicons may not be installed yet (e.g. while vim.pack's install prompt redraws the screen)
  local ok, devicons = pcall(require, 'nvim-web-devicons')
  local filetype_icon = ok and devicons.get_icon(vim.b.rel_path or "%f", vim.bo.filetype, { default = true }) or ""
  local filetype = (filetype_icon .. " " .. vim.bo.filetype):match("^%s*(.-)%s*$")


  return "%#StlMode# " ..
      mode ..
      " %*" ..
      get_git() ..
      path .. modified_icon .. lsp_progress .. "%=" .. diag .. "  " .. filetype .. "  " .. "%l:%c"
end

-- Friendly names for terminals running these programs, instead of the
-- raw "term://cwd//pid:cmd" buffer name.
local term_labels = { claude = "Claude Code", opencode = "OpenCode" }

-- Path shown in the statusline: relative to the file's git root, or ~-relative.
vim.api.nvim_create_autocmd({ "BufEnter", "TermOpen" }, {
  callback = function(ev)
    local file = vim.api.nvim_buf_get_name(ev.buf)
    if vim.startswith(file, "term://") then
      local exe = (file:match("^term://.-//%d+:(.*)$") or ""):match("^%s*(%S+)") or ""
      local label = term_labels[vim.fs.basename(exe)]
      if label then
        vim.b[ev.buf].rel_path = label
        return
      end
    end
    local root = file ~= "" and vim.fs.root(ev.buf, ".git") or nil
    if root and vim.startswith(file, root .. "/") then
      vim.b[ev.buf].rel_path = file:sub(#root + 2)
    else
      vim.b[ev.buf].rel_path = vim.fn.fnamemodify(file, ":~")
    end
  end,
})

-- One statusline at the bottom of the screen, showing the current window
vim.o.laststatus = 3
vim.o.statusline = "%!v:lua._statusline()"
