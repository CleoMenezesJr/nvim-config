-- ============================================================================
-- Keep nvim-pack-lock.json committed
-- ============================================================================
-- vim.pack rewrites the lockfile whenever a plugin is installed, updated or
-- deleted. This commits it right away so the repo never carries a stale lock
-- (and `git pull` doesn't abort because of uncommitted lockfile changes).

local config_dir = vim.fn.stdpath('config')
local lockfile = 'nvim-pack-lock.json'
local timer = assert(vim.uv.new_timer())

local function notify(msg, level)
  vim.schedule(function() vim.notify('vim.pack: ' .. msg, level) end)
end

local function commit_lockfile(sync)
  local function on_commit(res)
    if res.code == 0 then
      notify('lockfile commitado', vim.log.levels.INFO)
    else
      notify('falha ao commitar o lockfile\n' .. (res.stderr or ''), vim.log.levels.WARN)
    end
  end
  local commit_cmd = { 'git', 'commit', '--quiet', '--only', '-m', 'chore(pack): update lockfile', '--', lockfile }
  local diff_cmd = { 'git', 'diff', 'HEAD', '--quiet', '--', lockfile }
  -- exit code 1 = lockfile differs from HEAD; 0 = nothing to do; other = error
  if sync then
    if vim.system(diff_cmd, { cwd = config_dir }):wait().code == 1 then
      vim.system(commit_cmd, { cwd = config_dir, text = true }):wait()
    end
    return
  end
  vim.system(diff_cmd, { cwd = config_dir }, function(diff)
    if diff.code == 1 then vim.system(commit_cmd, { cwd = config_dir, text = true }, on_commit) end
  end)
end

local pending = false
local group = vim.api.nvim_create_augroup('pack-lock-autocommit', { clear = true })

-- PackChanged fires once per plugin, before the lockfile is written, so wait
-- until the whole batch is done before committing.
vim.api.nvim_create_autocmd('PackChanged', {
  group = group,
  callback = function()
    pending = true
    timer:stop()
    timer:start(2000, 0, vim.schedule_wrap(function()
      pending = false
      commit_lockfile(false)
    end))
  end,
})

-- Neovim may quit (e.g. the "Restart Neovim?" prompt after the startup
-- auto-update) before the timer fires: commit synchronously on the way out.
vim.api.nvim_create_autocmd('VimLeavePre', {
  group = group,
  callback = function()
    if not pending then return end
    pending = false
    timer:stop()
    commit_lockfile(true)
  end,
})

-- Safety net: pick up lockfile changes left behind by a session that was
-- killed or crashed before it could commit.
vim.api.nvim_create_autocmd('VimEnter', {
  group = group,
  once = true,
  callback = function() commit_lockfile(false) end,
})

-- Remove plugins that are on disk/in the lockfile but no longer vim.pack.add()-ed
-- by this config. Deleting triggers PackChanged, so the cleaned lock gets committed.
vim.api.nvim_create_user_command('PackClean', function()
  local stale = vim.iter(vim.pack.get())
      :filter(function(p) return not p.active end)
      :map(function(p) return p.spec.name end)
      :totable()
  if #stale == 0 then
    vim.notify('vim.pack: nenhum plugin órfão')
    return
  end
  vim.pack.del(stale)
end, { desc = 'Delete plugins no longer added by the config' })

-- Update every plugin and apply without the confirmation buffer.
vim.api.nvim_create_user_command('PackUpdate', function()
  vim.pack.update(nil, { force = true })
end, { desc = 'Update all plugins (lockfile is auto-committed)' })

-- After a `git pull` brings a new lockfile, align installed plugins with it.
vim.api.nvim_create_user_command('PackSync', function()
  vim.pack.update(nil, { target = 'lockfile', force = true })
end, { desc = 'Checkout plugins at the revisions in the lockfile' })
