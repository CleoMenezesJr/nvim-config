-- Claude Code PostToolUse hook (Edit|Write|MultiEdit): show the edited file at the
-- edited line in the Neovim that Claude is connected to (claudecode.nvim), without
-- taking focus. Run with `nvim --clean -l`; stays silent when there is no such Neovim.
---@diagnostic disable: undefined-global

local ok, input = pcall(vim.json.decode, io.read("a"))
if not ok or type(input) ~= "table" then return end
local tool_input = input.tool_input or {}
local resp = type(input.tool_response) == "table" and input.tool_response or {}
local path = resp.filePath or tool_input.file_path
if not path then return end

-- First changed line of the patch (hunks include context lines)
local lnum
local patch = resp.structuredPatch
if type(patch) == "table" and patch[1] then
  lnum = patch[1].newStart
  for _, l in ipairs(patch[1].lines or {}) do
    local c = l:sub(1, 1)
    if c == "+" or c == "-" then break end
    lnum = lnum + 1
  end
elseif resp.type == "create" then
  lnum = 1
end

-- The Neovim to talk to: $NVIM, else the one that owns Claude's IDE lock file
local server = os.getenv("NVIM")
local port = os.getenv("CLAUDE_CODE_SSE_PORT")
if (not server or server == "") and port then
  local dir = os.getenv("CLAUDE_CONFIG_DIR") or (os.getenv("HOME") .. "/.claude")
  local f = io.open(dir .. "/ide/" .. port .. ".lock")
  if f then
    local lock_ok, lock = pcall(vim.json.decode, f:read("a"))
    f:close()
    if lock_ok and lock.ideName == "Neovim" and lock.pid then
      local run = os.getenv("XDG_RUNTIME_DIR") or ("/run/user/" .. vim.uv.getuid())
      server = vim.fn.glob(run .. "/nvim." .. lock.pid .. ".*", false, true)[1]
    end
  end
end
if not server or server == "" then return end

local chan_ok, chan = pcall(vim.fn.sockconnect, "pipe", server, { rpc = true })
if not chan_ok or chan == 0 then return end
pcall(vim.rpcrequest, chan, "nvim_exec_lua",
  "local ok, m = pcall(require, 'config.agent_follow') if ok then m.notify(...) end",
  { path, lnum or vim.NIL })
vim.fn.chanclose(chan)
