-- REQUIRES: tree-sitter CLI (>= 0.26.1) and a C compiler to build parsers.
-- The CLI is installed automatically through mason if it is missing.
vim.pack.add({
  { src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" }
})

local ts = require("nvim-treesitter")

-- An old checkout of the `master` branch lacks this API; vim.pack does not switch
-- the branch of an installed plugin on its own, so ask for a sync and bail out.
if type(ts.get_available) ~= "function" then
  vim.schedule(function()
    vim.notify("nvim-treesitter is on the old `master` branch: run :PackSync and restart", vim.log.levels.WARN)
  end)
  return
end

-- Parsers installed up front. Any other language is installed the first time
-- a file of that type is opened.
local ensure_installed = {
  "bash", "css", "dockerfile", "html", "javascript", "json", "lua", "markdown",
  "markdown_inline", "python", "query", "tsx", "typescript", "vim", "vimdoc", "vue", "yaml",
}

local max_filesize = 100 * 1024 -- no treesitter for files over 100 KB

-- Run `cb` once the tree-sitter CLI is available, installing it via mason if needed.
local function with_cli(cb)
  if vim.fn.executable("tree-sitter") == 1 then return cb() end
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    vim.notify("treesitter: tree-sitter CLI not found and mason is unavailable", vim.log.levels.WARN)
    return
  end
  registry.refresh(function()
    local pkg = registry.get_package("tree-sitter-cli")
    if pkg:is_installed() then return vim.schedule(cb) end
    vim.notify("treesitter: installing tree-sitter CLI via mason…")
    pkg:install({}, vim.schedule_wrap(function(success, err)
      if success then
        cb()
      else
        vim.notify("treesitter: failed to install tree-sitter CLI\n" .. tostring(err), vim.log.levels.ERROR)
      end
    end))
  end)
end

local function start(buf, lang)
  if not vim.api.nvim_buf_is_valid(buf) then return false end
  local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
  if stat and stat.size > max_filesize then return true end -- handled: deliberately off
  return pcall(vim.treesitter.start, buf, lang)
end

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("treesitter-start", { clear = true }),
  callback = function(ev)
    local lang = vim.treesitter.language.get_lang(ev.match)
    if not lang or start(ev.buf, lang) then return end
    -- Parser missing: install it if nvim-treesitter knows the language, then start.
    if not vim.list_contains(ts.get_available(), lang) then return end
    with_cli(function()
      ts.install(lang):await(vim.schedule_wrap(function(err)
        if not err then start(ev.buf, lang) end
      end))
    end)
  end,
})

vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("treesitter-ensure", { clear = true }),
  once = true,
  callback = function()
    local installed = ts.get_installed()
    local missing = vim.tbl_filter(function(l) return not vim.list_contains(installed, l) end, ensure_installed)
    if #missing == 0 then return end
    with_cli(function()
      ts.install(missing):await(vim.schedule_wrap(function()
        -- Light up buffers that were opened while their parser was being built.
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          if vim.api.nvim_buf_is_loaded(buf) and not vim.treesitter.highlighter.active[buf] then
            local lang = vim.treesitter.language.get_lang(vim.bo[buf].filetype)
            if lang then start(buf, lang) end
          end
        end
      end))
    end)
  end,
})
