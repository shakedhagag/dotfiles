-- What terminal buffers run, who owns them, and where files opened from one go.

local M = {}

--- What terminal `buf` runs, restored ones included; nil if it is not one.
--- `cwd` follows the shell (OSC 7), else it is where the terminal started.
---@return { cwd: string, executable: string, running: boolean }?
M.info = function(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= 'terminal' then return nil end
  -- `term://{cwd}//{pid}:{cmd}`, which session files keep.
  local start_cwd, command = vim.api.nvim_buf_get_name(buf):match('^term://(.-)//%d+:(.*)$')
  local job = vim.b[buf].terminal_job_id
  return {
    -- No `term://` name: the directory of the window showing it, else global.
    cwd = vim.b[buf].osc7_dir or start_cwd or vim.fn.getcwd(vim.fn.bufwinid(buf)),
    executable = vim.fn.fnamemodify((command or ''):match('^%S*'), ':t'),
    running = type(job) == 'number' and job > 0 and vim.fn.jobwait({ job }, 0)[1] == -1,
  }
end

local claimed = {}

--- Terminals running one of these belong to another feature, so the terminal
--- dock leaves them alone.
---@param executables string[]
M.claim = function(executables)
  for _, exe in ipairs(executables) do
    claimed[exe] = true
  end
end

M.claimed = function(buf)
  local info = M.info(buf)
  return info ~= nil and claimed[info.executable] == true
end

M.is_editor_win = function(win)
  if not (win and vim.api.nvim_win_is_valid(win)) or vim.api.nvim_win_get_config(win).relative ~= '' then
    return false
  end
  return vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ''
end

--- Where to open a file: the current window, the previous one, then any other.
M.editor_win = function(exclude)
  local wins = vim.api.nvim_tabpage_list_wins(0)
  table.insert(wins, 1, vim.fn.win_getid(vim.fn.winnr('#')))
  table.insert(wins, 1, vim.api.nvim_get_current_win())
  for _, win in ipairs(wins) do
    if win ~= exclude and M.is_editor_win(win) and not vim.wo[win].winfixbuf then return win end
  end
end

vim.api.nvim_create_autocmd('TermRequest', {
  group = vim.api.nvim_create_augroup('config-term-osc7', {}),
  desc = 'Track terminal shell directory (OSC 7)',
  callback = function(ev)
    local dir = (ev.data and ev.data.sequence or ''):match('^\027%]7;file://[^/]*(/.*)')
    if not dir then return end
    dir = dir
      :gsub('\027\\$', '')
      :gsub('\007$', '')
      :gsub('%%(%x%x)', function(hex) return string.char(tonumber(hex, 16)) end)
    if vim.fn.isdirectory(dir) == 1 then vim.b[ev.buf].osc7_dir = dir end
  end,
})

-- For pasting elsewhere: blank out the agent chat markers that lead a line,
-- drop trailing whitespace and the common indent.
local clean_yank = function(lines)
  local out = {}
  for i, line in ipairs(lines) do
    out[i] = line:gsub('^(%s*)⏺', '%1 '):gsub('^(%s*)❯', '%1 '):gsub('%s+$', '')
  end
  return vim.split(vim.text.indent(0, table.concat(out, '\n')), '\n')
end

vim.api.nvim_create_autocmd('TextYankPost', {
  group = vim.api.nvim_create_augroup('config-term-yank', {}),
  desc = 'Clean up text yanked from a terminal',
  callback = function(ev)
    local event = vim.v.event
    if vim.bo[ev.buf].buftype ~= 'terminal' or event.operator ~= 'y' then return end
    local regname, regtype, lines = event.regname, event.regtype, clean_yank(event.regcontents)
    -- Writing a register from inside the yank is unsafe.
    vim.schedule(function()
      vim.fn.setreg(regname == '' and '"' or regname, lines, regtype)
      if regname ~= '' then return end
      -- An unnamed yank also went to the clipboard register ('clipboard').
      local clipboard = vim.opt.clipboard:get()
      if vim.tbl_contains(clipboard, 'unnamedplus') then vim.fn.setreg('+', lines, regtype) end
      if vim.tbl_contains(clipboard, 'unnamed') then vim.fn.setreg('*', lines, regtype) end
    end)
  end,
})

return M
