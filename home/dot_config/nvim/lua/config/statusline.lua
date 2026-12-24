local M = {}
local disabled = { dashboard = true, alpha = true, ministarter = true, snacks_dashboard = true }

-- Literal paths, branch names and terminal titles must not become status items.
local escape = function(text) return (text:gsub('%%', '%%%%')) end
local highlight = function(group, text) return '%#' .. group .. '#' .. escape(text) end

local relative_to = function(path, directory)
  local prefix = directory == '/' and '/' or directory .. '/'
  if vim.startswith(path, prefix) then return path:sub(#prefix + 1) end
end

-- Collapses the middle directories first and never the filename.
local shorten = function(path, budget)
  if vim.fn.strdisplaywidth(path) <= budget then return path end
  local parts = vim.split(path, '/', { plain = true })
  if #parts > 3 then path = table.concat({ parts[1], '…', parts[#parts - 1], parts[#parts] }, '/') end
  if vim.fn.strdisplaywidth(path) > budget then
    local directory, filename = path:match('^(.*)/([^/]+)$')
    if directory then path = vim.fn.pathshorten(directory) .. '/' .. filename end
  end
  return path
end

M.pretty_path = function()
  local name = vim.api.nvim_buf_get_name(0)
  local path, root_label
  if vim.bo.buftype == 'terminal' then
    path = vim.b.term_title or 'Terminal'
  elseif name == '' then
    path = '[No Name]'
  elseif vim.bo.buftype ~= '' or name:match('^%w+://') then
    path = vim.fn.fnamemodify(name, ':t')
  else
    local cwd = vim.fn.getcwd()
    -- From 'mini.git', so a redraw makes no filesystem or Git calls.
    local root = (vim.b.minigit_summary or {}).root or cwd
    path = relative_to(name, cwd) or relative_to(name, root) or vim.fn.fnamemodify(name, ':~')
    if root ~= cwd then root_label = '󱉭 ' .. vim.fs.basename(root) end
    path = shorten(path, math.max(20, math.floor(vim.o.columns * 0.45)))
  end

  local directory, filename = path:match('^(.*[/])([^/]+)$')
  filename = filename or path
  local text = directory and highlight('ConfigStatuslineDirectory', directory) or ''
  text = text .. highlight(vim.bo.modified and 'ConfigStatuslineModified' or 'ConfigStatuslineFilename', filename)
  if vim.bo.readonly then text = text .. highlight('ConfigStatuslineModified', ' 󰌾') end

  if _G.MiniIcons and name ~= '' and vim.bo.buftype == '' then
    local icon, hl = MiniIcons.get('file', name)
    text = highlight(hl, icon) .. ' ' .. text
  end
  if root_label and not MiniStatusline.is_truncated(100) then
    text = highlight('ConfigStatuslineRoot', root_label) .. ' ' .. text
  end
  return text
end

local diff = function()
  if MiniStatusline.is_truncated(90) then return '' end
  local summary, parts = vim.b.minidiff_summary or {}, {}
  for _, item in ipairs({
    { 'add', '+', 'MiniDiffSignAdd' },
    { 'change', '~', 'MiniDiffSignChange' },
    { 'delete', '-', 'MiniDiffSignDelete' },
  }) do
    local count = summary[item[1]] or 0
    if count > 0 then parts[#parts + 1] = highlight(item[3], item[2] .. count) end
  end
  return table.concat(parts, ' ')
end

local diagnostics = function()
  -- stylua: ignore
  local signs = {
    ERROR = '%#DiagnosticError# ', WARN = '%#DiagnosticWarn# ',
    INFO = '%#DiagnosticInfo# ', HINT = '%#DiagnosticHint#󰌵 ',
  }
  return vim.trim(MiniStatusline.section_diagnostics({ trunc_width = 80, icon = '', signs = signs }))
end

local recording = function()
  local register = vim.fn.reg_recording()
  return register ~= '' and highlight('DiagnosticWarn', '󰑋 @' .. register) or ''
end

local branch = function()
  if MiniStatusline.is_truncated(70) then return '' end
  local git = vim.b.minigit_summary or {}
  local head = git.head_name or ''
  if head == 'HEAD' then return (git.head or 'HEAD'):sub(1, 7) end
  return head
end

-- Each Powerline arrow takes the previous fill as foreground and the next one as
-- background.
local mode_and_branch = function(mode, mode_hl)
  local mode_group = mode_hl:gsub('MiniStatusline', 'ConfigStatusline')
  local head = branch()
  local text = highlight(mode_group, ' ' .. mode:upper() .. ' ')
  if head == '' then return text .. highlight(mode_group .. 'ToFilename', '') end
  return text
    .. highlight(mode_group .. 'ToBranch', '')
    .. highlight('ConfigStatuslineBranch', '  ' .. head .. ' ')
    .. highlight('ConfigStatuslineBranchToFilename', '')
end

M.active = function()
  if disabled[vim.bo.filetype] then return '' end
  local mode, mode_hl = MiniStatusline.section_mode({ trunc_width = 100 })
  return MiniStatusline.combine_groups({
    mode_and_branch(mode, mode_hl),
    '%<',
    { hl = 'MiniStatuslineFilename', strings = { M.pretty_path() } },
    '%=',
    { hl = 'MiniStatuslineFileinfo', strings = { recording(), diagnostics(), diff() } },
    { hl = 'MiniStatuslineFileinfo', strings = { '%p%%' } },
    { hl = mode_hl, strings = { '%l:%2v' } },
  })
end

local set_highlights = function()
  local get = function(name) return vim.api.nvim_get_hl(0, { name = name, link = false }) end
  local set = function(name, val) vim.api.nvim_set_hl(0, 'ConfigStatusline' .. name, val) end
  local base, normal = get('MiniStatuslineFilename'), get('Normal')
  local branch_bg = normal.fg or base.fg
  local text = normal.bg or 0x282c34

  -- stylua: ignore
  local mode_colors = {
    Normal = 'Function', Insert = 'String', Visual = 'Statement',
    Replace = 'DiagnosticError', Command = 'DiagnosticWarn', Other = 'Special',
  }
  for mode, color in pairs(mode_colors) do
    local fill = get(color).fg or get('MiniStatuslineMode' .. mode).bg or branch_bg
    set('Mode' .. mode, { fg = text, bg = fill })
    set('Mode' .. mode .. 'ToBranch', { fg = fill, bg = branch_bg })
    set('Mode' .. mode .. 'ToFilename', { fg = fill, bg = base.bg })
  end
  set('Branch', { fg = text, bg = branch_bg })
  set('BranchToFilename', { fg = branch_bg, bg = base.bg })

  set('Root', { fg = get('Special').fg, bg = base.bg })
  set('Directory', { fg = get('Comment').fg or base.fg, bg = base.bg })
  set('Filename', { fg = base.fg, bg = base.bg, bold = true })
  set('Modified', { fg = get('MatchParen').fg or get('DiagnosticWarn').fg, bg = base.bg, bold = true })
end

M.setup = function()
  require('mini.statusline').setup({ content = { active = M.active } })
  local group = vim.api.nvim_create_augroup('config-statusline', { clear = true })
  vim.api.nvim_create_autocmd('ColorScheme', { group = group, callback = set_highlights })
  vim.api.nvim_create_autocmd({ 'RecordingEnter', 'RecordingLeave' }, {
    group = group,
    callback = vim.schedule_wrap(function() vim.cmd.redrawstatus() end),
  })
  set_highlights()
end

return M
