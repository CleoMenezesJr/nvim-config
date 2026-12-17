vim.pack.add({
  --   "https://github.com/saghen/blink.cmp",
  "https://github.com/neovim/nvim-lspconfig"
})

local vue_ls_path = vim.fn.expand("$MASON/packages/vue-language-server")
local vue_plugin_path = vue_ls_path .. "/node_modules/@vue/language-server"

-- SDK ("org.gnome.Sdk//master") of the Flatpak manifest at the project root, if any
local function flatpak_sdk(root)
  for _, path in ipairs(vim.fn.glob(root .. "/*.json", true, true)) do
    local text = table.concat(vim.fn.readfile(path), "\n")
    local sdk = text:match('"sdk"%s*:%s*"([^"]+)"')
    local version = text:match('"runtime%-version"%s*:%s*"([^"]+)"')
    if sdk and version then return sdk .. "//" .. version end
  end
end

-- Directory of the most recently generated compile_commands.json
local function compile_commands_dir(root)
  local newest, newest_time
  for _, dir in ipairs({ "", "/build", "/_build", "/builddir", "/build/*", "/_build/*" }) do
    for _, path in ipairs(vim.fn.glob(root .. dir .. "/compile_commands.json", true, true)) do
      local time = vim.fn.getftime(path)
      if not newest_time or time > newest_time then
        newest, newest_time = vim.fs.dirname(path), time
      end
    end
  end
  return newest
end

-- Flatpak projects (Epiphany and other GNOME apps) are compiled against headers that
-- only exist inside their SDK, so clangd has to run in there to resolve them.
local function clangd_cmd(dispatchers, config)
  local root = config.root_dir or vim.fn.getcwd()
  local cmd = { "clangd" }
  local sdk = flatpak_sdk(root)
  local clangd = vim.fn.exepath("clangd")
  if sdk and clangd ~= "" and vim.fn.executable("flatpak-spawn") == 1 then
    cmd = {
      "flatpak-spawn", "--host", "--watch-bus",
      "flatpak", "run", "--filesystem=host", "--command=" .. vim.uv.fs_realpath(clangd), sdk,
    }
  end
  -- Without a .clang-format, don't format at all instead of imposing the LLVM style
  table.insert(cmd, "--fallback-style=none")
  local dir = compile_commands_dir(root)
  if dir then table.insert(cmd, "--compile-commands-dir=" .. dir) end
  return vim.lsp.rpc.start(cmd, dispatchers, { cwd = root })
end

-- Server configs
local servers = {
  clangd = {
    cmd = clangd_cmd,
    handlers = {
      -- "Included header X is not used directly" is wrong for config.h and for
      -- umbrella headers, both the norm in GNOME code
      ["textDocument/publishDiagnostics"] = function(err, result, ctx)
        if result then
          result.diagnostics = vim.tbl_filter(function(d)
            return d.code ~= "unused-includes"
          end, result.diagnostics)
        end
        vim.lsp.handlers["textDocument/publishDiagnostics"](err, result, ctx)
      end,
    },
  },
  lua_ls = {},
  -- vue_ls = {},
  ts_ls = {
    init_options = {
      plugins = {
        {
          name = "@vue/typescript-plugin",
          location = vue_plugin_path,
          languages = { "vue" },
        }
      }
    },
    filetypes = { "typescript", "javascript", "javascriptreact", "typescriptreact", "vue" },
  },
  eslint = {},
  tailwindcss = { filetypes = { "vue" } },
  cssls = {},
  jsonls = {},
  html = {
    on_attach = function(client, bufnr)
      local ft = vim.bo[bufnr].filetype

      if ft == "vue" then
        client.server_capabilities.documentFormattingProvider = false
      end
    end,
    filetypes = { "vue", "html" }
  },
  emmet_language_server = {
    init_options = {
      showExpandedAbbreviation = "always",
      showAbbreviationSuggestions = true,
    },
  },
  ruff = {},
  docker_language_server = {
    filetypes = { 'dockerfile', 'yaml.docker-compose' },
  },
}

-- Setup servers (default capabilities already include snippet support)
for server, config in pairs(servers) do
  vim.lsp.config(server, config)
  vim.lsp.enable(server)
end

-- LSP features
vim.lsp.inlay_hint.enable()
vim.lsp.linked_editing_range.enable(true) -- editing an HTML/Vue opening tag renames its closing tag
vim.lsp.on_type_formatting.enable()       -- format as you type, for servers that support it
vim.lsp.codelens.enable(true)             -- code lenses as virtual lines; run with grx
vim.diagnostic.config({
  -- Icons in the sign column; the statusline diagnostics segment reuses them
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = " ",
      [vim.diagnostic.severity.WARN] = " ",
      [vim.diagnostic.severity.INFO] = " ",
      [vim.diagnostic.severity.HINT] = " ",
    },
  },
  virtual_text = true,
  -- virtual_lines = true,
  underline = true
})

-- A set of options for better completion experience. See `:h completeopt`
vim.opt.completeopt = { "menuone", "noinsert", "preinsert", "popup", "preselect" }

-- Hides the ins-completion-menu messages. See `:h shm-c`
vim.opt.shortmess:append "c"

-- LSP auto completion
local kind_icons = {
  Text          = '󰉿',
  Method        = '󰆧',
  Function      = '󰊕',
  Constructor   = '',
  Field         = '󰜢',
  Variable      = '󰀫',
  Class         = '󰠱',
  Interface     = '',
  Module        = '',
  Property      = '󰜢',
  Unit          = '󰑭',
  Value         = '󰎠',
  Enum          = '',
  Keyword       = '󰌋',
  Snippet       = '',
  Color         = '󰏘',
  File          = '󰈙',
  Reference     = '󰈇',
  Folder        = '󰉋',
  EnumMember    = '',
  Constant      = '󰏿',
  Struct        = '󰙅',
  Event         = '',
  Operator      = '󰆕',
  TypeParameter = '',
}

local kind_hl = {
  Text          = 'String',
  Method        = 'Function',
  Function      = 'Function',
  Constructor   = 'Special',
  Field         = '@variable.member',
  Variable      = '@variable',
  Class         = 'Type',
  Interface     = 'Type',
  Module        = '@module',
  Property      = '@property',
  Unit          = 'Number',
  Value         = 'Number',
  Enum          = 'Type',
  Keyword       = 'Keyword',
  Snippet       = 'Conceal',
  Color         = 'Special',
  File          = 'Directory',
  Reference     = '@markup.link',
  Folder        = 'Directory',
  EnumMember    = 'Constant',
  Constant      = 'Constant',
  Struct        = 'Type',
  Event         = 'Special',
  Operator      = 'Operator',
  TypeParameter = 'Type',
}

-- Folds from the server's folding ranges, when it has them (else treesitter, init.lua)
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not (client and client:supports_method("textDocument/foldingRange")) then return end
    for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
      vim.wo[win][0].foldexpr = "v:lua.vim.lsp.foldexpr()"
    end
  end,
})

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not (client and client:supports_method("textDocument/completion")) then return end
    vim.lsp.completion.enable(true, client.id, ev.buf, {
      autotrigger = true, -- server trigger characters ("." ":" "<" …)
      commit_characters = false, -- only <C-y> accepts, not typing "(" "." ";" …
      convert = function(item)
        local kind = vim.lsp.protocol.CompletionItemKind[item.kind] or 'Text'
        return {
          abbr = (kind_icons[kind] or '') .. ' ' .. (item.label or ''),
          kind = kind,
          abbr_hlgroup = kind_hl[kind],
        }
      end,
    })
    -- Native autocompletion (0.12): open the menu on every keystroke, fed by
    -- the LSP omnifunc, instead of faking every character as a trigger.
    vim.bo[ev.buf].autocomplete = true
    vim.bo[ev.buf].complete = "o"
  end,
})
