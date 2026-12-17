-- Format C files on save in projects that ship an uncrustify config (Epiphany).
-- Same steps as Epiphany's data/check-code-style, which its CI runs: uncrustify,
-- then lineup-parameters; headers and contrib/ are left alone.

local function run(cmd, input)
  local ok, res = pcall(function()
    return vim.system(cmd, { stdin = input, text = true }):wait(5000)
  end)
  if ok and res.code == 0 and res.stdout ~= "" then return res.stdout end
  local err = ok and res.stderr or res
  vim.notify(("%s falhou, arquivo salvo sem formatar\n%s"):format(vim.fs.basename(cmd[1]), err), vim.log.levels.WARN)
end

local warned = false

local function format(buf)
  local file = vim.api.nvim_buf_get_name(buf)
  local data = vim.fs.root(buf, "data/uncrustify.cfg") -- the data/ directory itself
  if not data or file:find("/contrib/", 1, true) then return end
  if vim.fn.executable("uncrustify") == 0 then
    if not warned then
      vim.notify("uncrustify não está instalado, salvando sem formatar", vim.log.levels.WARN)
      warned = true
    end
    return
  end

  local old = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  local new = run({ "uncrustify", "-q", "-l", "C", "-c", data .. "/uncrustify.cfg" }, old)
  if not new then return end

  -- Run our own copy of Epiphany's script: executing the repository's one on every
  -- save would need a trust prompt
  if vim.uv.fs_stat(data .. "/lineup-parameters") then
    new = run({ vim.fn.stdpath("config") .. "/scripts/lineup-parameters" }, new)
    if not new then return end
  end

  -- Replace only the changed lines, so the cursor, marks and folds stay put
  local lines = vim.split(new:gsub("\n$", ""), "\n")
  local hunks = vim.text.diff(old, new, { result_type = "indices" })
  for i = #hunks, 1, -1 do
    local a, a_count, b, b_count = unpack(hunks[i])
    local first = a_count == 0 and a or a - 1
    vim.api.nvim_buf_set_lines(buf, first, first + a_count, false, vim.list_slice(lines, b, b + b_count - 1))
  end
end

vim.api.nvim_create_autocmd("BufWritePre", {
  desc = "Format with the project's uncrustify config",
  group = vim.api.nvim_create_augroup("uncrustify", { clear = true }),
  pattern = "*.c",
  callback = function(ev) format(ev.buf) end,
})
