-- ============================================================================
-- Keep nvim-pack-lock.json committed
-- ============================================================================
-- vim.pack rewrites the lockfile whenever a plugin is installed, updated or
-- deleted. This commits and pushes it right away so every machine stays in
-- sync (and `git pull` doesn't abort because of uncommitted lockfile changes).

local config_dir = vim.fn.stdpath('config')
local lockfile = 'nvim-pack-lock.json'
local timer = assert(vim.uv.new_timer())

-- Inside Flatpak the host SSH agent socket is not mounted, so a local `git
-- push` has no credentials. Run it on the host through flatpak-spawn instead.
local push_on_host = vim.env.FLATPAK_ID ~= nil and vim.fn.executable('flatpak-spawn') == 1

local function notify(msg, level)
  vim.schedule(function() vim.notify('vim.pack: ' .. msg, level) end)
end

-- git commands that talk to the remote (fetch/pull/push) need the host's SSH
-- agent when running inside Flatpak.
local function remote_git(args)
  local cmd = push_on_host and { 'flatpak-spawn', '--host', 'git', '-C', config_dir } or { 'git' }
  vim.list_extend(cmd, args)
  return cmd
end

local M = {}

-- Check the remote for new commits before updating plugins, and pull them
-- first, so the lockfile commit made after the update lands on top of the
-- remote instead of diverging from it. Calls `on_done(ok)` on the main loop;
-- `ok` is false when the pull failed and the update should not run.
function M.sync_before_update(on_done)
  local done = vim.schedule_wrap(on_done)
  vim.system(remote_git({ 'fetch', '--quiet' }), { cwd = config_dir, text = true, timeout = 15000 }, function(fetch)
    if fetch.code ~= 0 then
      notify('não foi possível verificar commits no remoto (git fetch)\n' .. (fetch.stderr or ''), vim.log.levels.WARN)
      return done(true)
    end
    -- Callbacks run in a fast event context, where :wait() is not allowed,
    -- so each step chains the next one asynchronously.
    vim.system({ 'git', 'rev-list', '--count', 'HEAD..@{u}' }, { cwd = config_dir, text = true }, function(count)
      local incoming = tonumber(vim.trim(count.stdout or '')) or 0
      if count.code ~= 0 or incoming == 0 then return done(true) end

      notify(('%d commit(s) novo(s) no remoto, puxando antes de atualizar'):format(incoming), vim.log.levels.INFO)
      vim.system(remote_git({ 'pull', '--rebase', '--autostash', '--quiet' }), { cwd = config_dir, text = true, timeout = 30000 }, function(pull)
        if pull.code == 0 then
          notify('commits do remoto aplicados (git pull)', vim.log.levels.INFO)
          return done(true)
        end
        notify('falha no git pull, atualização de plugins cancelada\n' .. (pull.stderr or ''), vim.log.levels.ERROR)
        -- Don't leave the repo mid-rebase; the user resolves it by hand.
        vim.system({ 'git', 'rebase', '--abort' }, { cwd = config_dir }, function() done(false) end)
      end)
    end)
  end)
end

local function push_lockfile(sync)
  local cmd = remote_git({ 'push' })
  local opts = { cwd = config_dir, text = true, timeout = 15000 }
  local function on_push(res)
    if res.code == 0 then
      notify('lockfile enviado (git push)', vim.log.levels.INFO)
    else
      notify('falha ao enviar o lockfile (git push)\n' .. (res.stderr or ''), vim.log.levels.WARN)
    end
  end
  if sync then
    on_push(vim.system(cmd, opts):wait())
    return
  end
  vim.system(cmd, opts, on_push)
end

local function commit_lockfile(sync)
  local function on_commit(res)
    if res.code == 0 then
      notify('lockfile commitado', vim.log.levels.INFO)
      push_lockfile(sync)
    else
      notify('falha ao commitar o lockfile\n' .. (res.stderr or ''), vim.log.levels.WARN)
    end
  end
  local commit_cmd = { 'git', 'commit', '--quiet', '--only', '-m', 'chore(pack): update lockfile', '--', lockfile }
  local diff_cmd = { 'git', 'diff', 'HEAD', '--quiet', '--', lockfile }
  -- exit code 1 = lockfile differs from HEAD; 0 = nothing to do; other = error
  if sync then
    if vim.system(diff_cmd, { cwd = config_dir }):wait().code == 1 then
      on_commit(vim.system(commit_cmd, { cwd = config_dir, text = true }):wait())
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

-- Plugin management uses the built-in commands (Nvim 0.13); each triggers
-- PackChanged, so the lockfile is committed as above:
--   :packupdate!            update every plugin without the confirmation buffer
--   :packupdate! ++lockfile align plugins with the lockfile (e.g. after git pull)
--   :packdel ++all          remove plugins no longer vim.pack.add()-ed

return M
