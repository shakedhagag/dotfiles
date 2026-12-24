-- LazyGit in a float. Pressing `e` there opens the file in this Neovim: an
-- overlay config points LazyGit's edit commands at a script that calls
-- `Config.lazygit_edit()` through `$NVIM`. Contract: 'docs/lazygit-contract.md'.

local term = require('config.term')

term.claim({ 'lazygit' })

-- Hides the float rather than closing it, so reopening LazyGit is instant.
Config.lazygit_edit = function(file, line)
  for _, t in ipairs(Snacks.terminal.list()) do
    if type(t.cmd) == 'table' and t.cmd[1] == 'lazygit' then t:hide() end
  end
  local win = term.editor_win()
  if win then vim.api.nvim_set_current_win(win) end
  vim.cmd.drop(vim.fn.fnameescape(file))
  if line > 0 then vim.api.nvim_win_set_cursor(0, { math.min(line, vim.api.nvim_buf_line_count(0)), 0 }) end
  return ''
end

local ensure_lazygit_remote_config = function()
  local cache = vim.fn.stdpath('cache')
  -- $1 file, $2 line (optional). `--remote-expr` works in any mode; replayed
  -- keys would be typed into LazyGit, as Snacks re-enters Terminal mode.
  local script = vim.fs.joinpath(cache, 'lazygit-nvim-edit.sh')
  vim.fn.writefile({
    '[ -z "$NVIM" ] && exec nvim ${2:+"+$2"} -- "$1"',
    "file=$(printf '%s' \"$1\" | sed \"s/'/''/g\")",
    [[exec nvim --server "$NVIM" --remote-expr "v:lua.Config.lazygit_edit('$file', ${2:-0})" >/dev/null]],
  }, script)

  local config_path = vim.fs.joinpath(cache, 'lazygit-nvim-remote.yml')
  vim.fn.writefile({
    'os:',
    ("  edit: 'sh %s {{filename}}'"):format(script),
    ("  editAtLine: 'sh %s {{filename}} {{line}}'"):format(script),
    ("  editAtLineAndWait: 'sh %s {{filename}} {{line}}'"):format(script),
    '  editInTerminal: false',
    'promptToReturnFromSubprocess: false',
  }, config_path)
  return config_path
end

---@param open 'open'|'log_file' `Snacks.lazygit` entry point
local lazygit = function(open)
  return function()
    local config_files = {}
    local default_config = vim.fs.joinpath(vim.env.HOME, '.config/lazygit/config.yml')
    if vim.uv.fs_stat(default_config) then table.insert(config_files, default_config) end
    table.insert(config_files, ensure_lazygit_remote_config())
    vim.env.LG_CONFIG_FILE = table.concat(config_files, ',')

    -- `configure`: Snacks would override the shared 'lazygit/config.yml' theme.
    Snacks.lazygit[open]({ configure = false })
  end
end

vim.keymap.set('n', '<Leader>gg', lazygit('open'), { desc = 'Open LazyGit' })
vim.keymap.set('n', '<Leader>gG', lazygit('log_file'), { desc = 'LazyGit log buffer' })
