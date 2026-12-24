-- Opens paths and URLs from terminal output, by mouse ('20_keymaps.lua') or
-- with `gf` in the scrollback.

local term = require('config.term')

Config.TerminalLinks = {}
local links = Config.TerminalLinks

local line_at = function(buf, row) return vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1] or '' end
local not_found = function(path) vim.notify('File not found: ' .. path, vim.log.levels.WARN) end

-- The path at `column`, not just the first on the line. Parentheses and square
-- brackets can be part of route directory names.
links.location = function(text, column)
  local filename = [[([^%s:"'`<>|]+)]]
  for _, pattern in ipairs({ filename .. ':(%d+):(%d+)', filename .. '%((%d+),%s*(%d+)%)', filename .. ':(%d+)' }) do
    local from = 1
    while true do
      local first, last, path, line, col = text:find(pattern, from)
      if not first then break end
      if first <= column and column <= last then
        -- Stack traces put an extra '(' before the path: fn (/path:12:4).
        local _, opens = path:gsub('%(', '')
        local _, closes = path:gsub('%)', '')
        if opens > closes then path = path:gsub('^%(', '') end
        return { path = path, line = tonumber(line), col = tonumber(col) or 1 }
      end
      from = last + 1
    end
  end
  for first, path, last in text:gmatch('()([^%s"\'`<>|]+)()') do
    if first <= column and column < last then
      path = path:gsub('[,;:]$', '')
      if path:find('/', 1, true) or path:match('%.[%w]+$') then return { path = path, line = 1, col = 1 } end
    end
  end
end

-- Drops trailing punctuation, and a closing bracket the URL never opened.
local trim_url = function(url)
  local openers = { [')'] = '%(', [']'] = '%[' }
  while true do
    local last = url:sub(-1)
    if openers[last] then
      local _, opens = url:gsub(openers[last], '')
      local _, closes = url:gsub('%' .. last, '')
      if closes <= opens then return url end
    elseif not last:find('[,.;:]') then
      return url
    end
    url = url:sub(1, -2)
  end
end

-- Checked before `links.location`, which reads `//localhost:3000` as a path
-- with a line number. `file://` is left to it, so stack frames like
-- `at f (file:///app/x.js:10:5)` open in the editor.
links.url = function(text, column)
  for first, url, last in text:gmatch('()(%a[%w+.-]*://[^%s"\'`<>|]+)()') do
    if first <= column and column < last then
      if url:lower():find('^file://') then return nil end
      return trim_url(url)
    end
  end
end

local chrome_win = [[C:\Program Files\Google\Chrome\Application\chrome.exe]]
local open_url = function(url)
  local opts
  if vim.fn.has('win32') == 1 and vim.fn.executable(chrome_win) == 1 then
    -- Windows' default browser registration can be stale; prefer Chrome.
    opts = { cmd = { chrome_win } }
  elseif vim.env.BROWSER and vim.env.BROWSER ~= '' then
    -- e.g. WSL, where .zshrc points $BROWSER at Windows Chrome (quoted).
    opts = { cmd = { (vim.env.BROWSER:gsub("^'(.*)'$", '%1')) } }
  end
  local _, err = vim.ui.open(url, opts)
  if err then vim.notify('Could not open ' .. url .. ': ' .. err, vim.log.levels.WARN) end
end

local open_file = function(source, path, location)
  if not vim.api.nvim_win_is_valid(source) then return end
  vim.cmd('stopinsert')
  local target = term.editor_win(source)
  if target then
    vim.api.nvim_set_current_win(target)
  else
    -- Keep a lone terminal below the editor, never turn the dock into a side pane.
    vim.cmd('topleft new')
  end
  local ok, err = pcall(vim.cmd.edit, { args = { vim.fn.fnameescape(path) } })
  if not ok then return vim.notify(tostring(err), vim.log.levels.WARN) end
  local line = math.max(1, math.min(location.line, vim.api.nvim_buf_line_count(0)))
  vim.api.nvim_win_set_cursor(0, { line, math.max(0, math.min(location.col - 1, #line_at(0, line))) })
  vim.cmd('normal! zvzz')
end

-- Files under `root` whose path ends in `path`.
local search_repo = function(root, path, on_matches)
  local suffix = '/' .. path:gsub('^%./', '')
  local command = { 'rg', '--files', '--hidden', '-g', '!.git', '-g', '!node_modules' }
  vim.system(command, { cwd = root, text = true, timeout = 2000 }, function(result)
    local files = result.code == 0 and vim.split(result.stdout, '\n', { trimempty = true }) or {}
    local matches = vim.tbl_filter(function(file) return vim.endswith('/' .. file, suffix) end, files)
    table.sort(matches)
    vim.schedule(function() on_matches(matches) end)
  end)
end

links.open = function(win, row, column)
  if not vim.api.nvim_win_is_valid(win) or row < 1 then return end
  local buf = vim.api.nvim_win_get_buf(win)
  local info = term.info(buf)
  if not info then return end

  local text = line_at(buf, row)
  local url = links.url(text, column)
  if url then return open_url(url) end
  local location = links.location(text, column)
  if not location then return end

  local path = location.path:gsub('^~/', vim.env.HOME .. '/')
  if vim.startswith(path, '/') then
    if vim.fn.filereadable(path) == 0 then return not_found(path) end
    return open_file(win, path, location)
  end

  -- Output can be relative to the package or to the workspace root.
  local root = vim.fs.root(info.cwd, '.git') or info.cwd
  local dir = info.cwd
  while true do
    local file = vim.fs.normalize(dir .. '/' .. path)
    if vim.fn.filereadable(file) == 1 then return open_file(win, file, location) end
    if dir == root or dir == vim.fs.dirname(dir) then break end
    dir = vim.fs.dirname(dir)
  end

  -- Workspace runners print package-relative paths while the shell stays at the
  -- root, so several packages can match.
  if vim.fn.executable('rg') == 0 or vim.startswith(path, '../') then return not_found(path) end
  search_repo(root, path, function(matches)
    if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= buf then return end
    if #matches == 0 then return not_found(path) end
    if #matches == 1 then return open_file(win, root .. '/' .. matches[1], location) end
    vim.ui.select(matches, { prompt = 'Open terminal path:' }, function(choice)
      if choice then open_file(win, root .. '/' .. choice, location) end
    end)
  end)
end

links.mouse = function(fallback)
  local mouse = vim.fn.getmousepos()
  if mouse.winid == 0 or mouse.line == 0 or not vim.api.nvim_win_is_valid(mouse.winid) then return fallback end
  local buf = vim.api.nvim_win_get_buf(mouse.winid)
  if vim.bo[buf].buftype ~= 'terminal' then return fallback end
  local text = line_at(buf, mouse.line)
  if not (links.url(text, mouse.column) or links.location(text, mouse.column)) then return fallback end
  -- Expression mappings cannot switch windows or edit buffers directly.
  vim.schedule(function() links.open(mouse.winid, mouse.line, mouse.column) end)
  return ''
end

local attach = function(buf)
  vim.keymap.set('n', 'gf', function()
    local cursor = vim.api.nvim_win_get_cursor(0)
    links.open(vim.api.nvim_get_current_win(), cursor[1], cursor[2] + 1)
  end, { buf = buf, desc = 'Open terminal file at cursor' })
end

vim.api.nvim_create_autocmd('TermOpen', {
  group = vim.api.nvim_create_augroup('config-terminal-links', {}),
  desc = 'Open terminal file at cursor with gf',
  callback = function(ev) attach(ev.buf) end,
})
for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if term.info(buf) then attach(buf) end
end
