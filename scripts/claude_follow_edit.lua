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

local function connect(addr)
  if not addr or addr == "" then return nil end
  local sock_ok, chan = pcall(vim.fn.sockconnect, "pipe", addr, { rpc = true })
  if sock_ok and chan ~= 0 then return chan end
end

-- The Neovim to talk to. Not $NVIM nor the lock file's pid: under Flatpak every Neovim
-- has the same pid and they share one runtime dir, so those reach whichever started last.
-- 1. The Neovim whose terminal runs Claude (see config/agent_follow.lua)
local chan = connect(os.getenv("NVIM_AGENT_FOLLOW"))
-- 2. Claude started outside Neovim and connected with /ide: the one owning its port
local port = tonumber(os.getenv("CLAUDE_CODE_SSE_PORT") or "")
if not chan and port then
  local run = os.getenv("XDG_RUNTIME_DIR") or ("/run/user/" .. vim.uv.getuid())
  local socks = vim.fn.glob(run .. "/nvim-agent.*", false, true)
  vim.list_extend(socks, vim.fn.glob(run .. "/.flatpak/*/xdg-run/nvim-agent.*", false, true))
  for _, addr in ipairs(socks) do
    local c = connect(addr)
    if c then
      local req_ok, p = pcall(vim.rpcrequest, c, "nvim_exec_lua",
        "local ok, m = pcall(require, 'config.agent_follow') return ok and m.claude_port and m.claude_port() or nil", {})
      if req_ok and p == port then
        chan = c
        break
      end
      vim.fn.chanclose(c)
    end
  end
end
if not chan then return end

pcall(vim.rpcrequest, chan, "nvim_exec_lua",
  "local ok, m = pcall(require, 'config.agent_follow') if ok then m.notify(...) end",
  { path, lnum or vim.NIL })
vim.fn.chanclose(chan)
