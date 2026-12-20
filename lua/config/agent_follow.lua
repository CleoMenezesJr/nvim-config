-- Show files edited by Claude Code / OpenCode at the edited line, in an editor window
-- of the current tab, without moving focus away from the agent's terminal.
--
-- Claude Code: PostToolUse hook (scripts/claude_follow_edit.lua) calls M.show()
-- with the line from the tool's patch. OpenCode: `file.edited` events give no line,
-- so it is found by diffing the buffer (snapshotted before the reload) with the file.

local M = {}

local ns = vim.api.nvim_create_namespace("agent_follow")

-- A socket of our own for the hook. The default one (nvim.<pid>.0) is unreliable under
-- Flatpak: every instance runs in its own pid namespace with the same pid, all sharing
-- one XDG_RUNTIME_DIR, so they fight over the same path and only the last one is reachable.
-- Exported for the agent terminals started from here; `nvim-agent.*` lets the hook find it
-- by claudecode port otherwise.
do
  local dir = vim.env.XDG_RUNTIME_DIR or vim.fn.stdpath("run")
  local id = string.format("%x%x", vim.uv.hrtime(), math.random(0, 0xffffff))
  local ok, addr = pcall(vim.fn.serverstart, dir .. "/nvim-agent." .. id)
  if ok and addr ~= "" then vim.env.NVIM_AGENT_FOLLOW = addr end
end

-- Port of this Neovim's claudecode.nvim server, for the hook (Claude started outside Neovim)
function M.claude_port()
  local ok, cc = pcall(require, "claudecode")
  return ok and cc.state and cc.state.port or nil
end

local function is_editor_win(win)
  if vim.api.nvim_win_get_config(win).relative ~= "" then return false end
  if vim.wo[win].diff then return false end
  return vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
end

-- Window to show the file in: the one already showing it, else the last editor
-- window used, else the largest one. Opens one beside the terminal if there is none.
local function target_win(buf)
  local wins = vim.tbl_filter(is_editor_win, vim.api.nvim_tabpage_list_wins(0))
  for _, win in ipairs(wins) do
    if vim.api.nvim_win_get_buf(win) == buf then return win end
  end
  local cur = vim.api.nvim_get_current_win()
  if is_editor_win(cur) then return cur end
  local prev = vim.fn.win_getid(vim.fn.winnr("#"))
  if prev ~= 0 and is_editor_win(prev) then return prev end
  table.sort(wins, function(a, b)
    return vim.api.nvim_win_get_width(a) * vim.api.nvim_win_get_height(a)
        > vim.api.nvim_win_get_width(b) * vim.api.nvim_win_get_height(b)
  end)
  if wins[1] then return wins[1] end
  return vim.api.nvim_open_win(buf, false, { split = "left", win = cur })
end

-- First changed line in `new` compared to `old` (lists of lines)
local function first_change(old, new)
  local hunks = vim.text.diff(table.concat(old, "\n") .. "\n", table.concat(new, "\n") .. "\n",
    { result_type = "indices" })
  local h = hunks and hunks[1]
  if not h then return nil end
  return h[4] == 0 and h[3] + 1 or h[3] -- pure deletion: the line after it
end

-- Fallback for files not loaded: first hunk against git's index
local function git_first_change(path)
  local out = vim.fn.systemlist({ "git", "-C", vim.fs.dirname(path), "diff", "-U0", "--no-color", "--", path })
  for _, l in ipairs(out) do
    local start, count = l:match("^@@ %-%S+ %+(%d+),?(%d*) @@")
    if start then
      start = tonumber(start)
      return count == "0" and start + 1 or start
    end
  end
end

local function has_diff_tab_open()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[win].diff then return true end
  end
  return false
end

---@param path string
---@param lnum? integer
---@param old_lines? string[] buffer contents before the edit
---@param tries? integer
function M.show(path, lnum, old_lines, tries)
  path = vim.fs.normalize(vim.fn.fnamemodify(path, ":p"))
  if vim.fn.filereadable(path) == 0 then return end
  tries = tries or 0
  -- An accepted edit's diff tab is still closing: wait for the tab underneath
  if has_diff_tab_open() and tries < 10 then
    return vim.defer_fn(function() M.show(path, lnum, old_lines, tries + 1) end, 100)
  end

  local buf = vim.fn.bufnr(path)
  local loaded = buf ~= -1 and vim.api.nvim_buf_is_loaded(buf)
  if loaded and not vim.bo[buf].modified then
    old_lines = old_lines or vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    vim.cmd.checktime(buf) -- reload it (autoread)
  end
  if not lnum then
    if old_lines then
      local ok, new = pcall(vim.fn.readfile, path)
      if ok then lnum = first_change(old_lines, new) end
    elseif not loaded then
      lnum = git_first_change(path)
    end
  end

  if buf == -1 then buf = vim.fn.bufadd(path) end
  local win = target_win(buf)
  if vim.api.nvim_win_get_buf(win) ~= buf then
    -- :edit runs in the window without entering it (filetype, BufRead autocmds, ...)
    vim.api.nvim_win_call(win, function() vim.cmd.edit(vim.fn.fnameescape(path)) end)
    buf = vim.api.nvim_win_get_buf(win)
  end
  vim.bo[buf].buflisted = true

  local count = vim.api.nvim_buf_line_count(buf)
  lnum = math.max(1, math.min(lnum or 1, count))
  vim.api.nvim_win_set_cursor(win, { lnum, 0 })
  vim.api.nvim_win_call(win, function()
    local top = lnum - math.floor(vim.api.nvim_win_get_height(win) / 2)
    vim.fn.winrestview({ topline = math.max(1, top) })
  end)

  -- Flash the edited line
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  vim.hl.range(buf, ns, "IncSearch", { lnum - 1, 0 }, { lnum - 1, -1 }, { timeout = 800 })
end

-- Entry point for the Claude Code hook (RPC): return right away, work later
function M.notify(path, lnum)
  vim.schedule(function() M.show(path, lnum) end)
end

-- Whether `path` is inside this Neovim's project: the cwd of any tab (tab-local or global)
local function in_project(path)
  path = vim.fn.resolve(vim.fs.normalize(path))
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local cwd = vim.fn.resolve(vim.fs.normalize(vim.fn.getcwd(-1, vim.api.nvim_tabpage_get_number(tab))))
    if vim.fs.relpath(cwd, path) then return true end
  end
  return false
end

-- OpenCode: snapshot the buffer now, before opencode.nvim's scheduled :checktime
vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("agent_follow", { clear = true }),
  pattern = "OpencodeEvent:file.edited",
  callback = function(ev)
    local data = ev.data and ev.data.event
    local file = data and (data.data or data.properties or {}).file
    if not file then return end
    file = vim.fn.fnamemodify(file, ":p")
    -- The OpenCode service is shared: its events cover every project, not just this one
    if not in_project(file) then return end
    local buf = vim.fn.bufnr(file)
    local old = buf ~= -1 and vim.api.nvim_buf_is_loaded(buf) and not vim.bo[buf].modified
        and vim.api.nvim_buf_get_lines(buf, 0, -1, false) or nil
    vim.schedule(function() M.show(file, nil, old) end)
  end,
})

return M
