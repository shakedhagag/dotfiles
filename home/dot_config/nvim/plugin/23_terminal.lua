-- The terminal dock: one bottom split with its own tabs, one per terminal job.

local term = require('config.term')

Config.Terminal = {}

local state = {
  items = {}, ---@type { buf: integer, name: string, cwd: string }[]
  active = 1,
  win = nil, ---@type integer?
  height = 16,
  prev_win = nil, ---@type integer?
  counter = 0,
}

-- State ======================================================================

local is_valid_win = function(win) return win ~= nil and vim.api.nvim_win_is_valid(win) end

local is_float = function(win) return vim.api.nvim_win_get_config(win).relative ~= '' end

local index_of = function(buf)
  for i, item in ipairs(state.items) do
    if item.buf == buf then return i end
  end
end

local prune_items = function()
  local active = state.items[state.active]
  state.items = vim.tbl_filter(function(item) return vim.api.nvim_buf_is_valid(item.buf) end, state.items)
  local index = active and index_of(active.buf) or state.active
  state.active = math.max(1, math.min(index, #state.items))
end

local add_item = function(buf, name, cwd)
  table.insert(state.items, { buf = buf, name = name, cwd = cwd })
  vim.b[buf].is_dock_terminal = true
  vim.b[buf].terminal_dock_name = name
end

local record_prev_win = function()
  local cur = vim.api.nvim_get_current_win()
  if cur ~= state.win and term.is_editor_win(cur) then state.prev_win = cur end
end

-- Dock window ================================================================

Config.Terminal.winbar = function()
  prune_items()
  local tabs = {}
  for i, item in ipairs(state.items) do
    local hl = i == state.active and 'MiniTablineCurrent' or 'MiniTablineHidden'
    local name = item.name:gsub('%%', '%%%%')
    tabs[i] = ('%%#%s#%%%d@v:lua.Config.Terminal.select@  %d:%s  %%X'):format(hl, i, i, name)
  end
  return table.concat(tabs, '%#MiniTablineSeparator#│')
    .. '%#MiniTablineFill#%=%#MiniTablineHint# [H/L] tab  [t] new  [r] rename  [x] close  [q] hide %#MiniTablineFill#'
end

local refresh_winbar = function()
  if not is_valid_win(state.win) then return end
  vim.wo[state.win].winbar = '%!v:lua.Config.Terminal.winbar()'
  vim.cmd('redrawstatus')
end

local configure_dock_win = function()
  local wo = vim.wo[state.win]
  wo.winfixheight = true
  wo.winfixwidth = false
  wo.number = false
  wo.relativenumber = false
  wo.signcolumn = 'no'
  wo.foldcolumn = '0'
  wo.statuscolumn = ''
  wo.spell = false
  refresh_winbar()
end

local close_dock_win = function(force)
  local win = state.win
  state.win = nil
  if is_valid_win(state.prev_win) then vim.api.nvim_set_current_win(state.prev_win) end
  if is_valid_win(win) and #vim.api.nvim_tabpage_list_wins(0) > 1 then vim.api.nvim_win_close(win, force) end
end

local attach_buf_keymaps = function(buf)
  local map = function(modes, lhs, rhs, desc)
    vim.keymap.set(modes, lhs, rhs, { buf = buf, silent = true, nowait = true, desc = desc })
  end

  map('t', '<Esc><Esc>', [[<C-\><C-n>]], 'Normal mode in terminal')
  map({ 'n', 't' }, '<S-Left>', Config.Terminal.prev, 'Previous terminal tab')
  map({ 'n', 't' }, '<S-Right>', Config.Terminal.next, 'Next terminal tab')
  map('n', 'H', Config.Terminal.prev, 'Previous terminal tab')
  map('n', 'L', Config.Terminal.next, 'Next terminal tab')
  map('n', 't', Config.Terminal.new, 'New terminal tab')
  map('n', 'r', Config.Terminal.rename, 'Rename terminal tab')
  map('n', 'x', Config.Terminal.close, 'Close terminal tab')
  map('n', 'q', Config.Terminal.hide, 'Hide terminal dock')
  for i = 1, 9 do
    map('n', tostring(i), function() Config.Terminal.select(i) end, 'Terminal tab ' .. i)
  end
end

-- Adoption ===================================================================
-- Terminals from `:terminal` or a restored session are not in `state`. Take
-- over their running jobs and gather their splits into one dock.

-- Leaves out terminals that another module claimed or gave a filetype (agent
-- chats, LazyGit), and those shown in a float or another tabpage.
local adoptable_info = function(buf, tab)
  local info = term.info(buf)
  if not (info and info.running) or term.claimed(buf) then return end
  local ft = vim.bo[buf].filetype
  if ft ~= '' and ft ~= 'terminal' then return end
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if is_float(win) or vim.api.nvim_win_get_tabpage(win) ~= tab then return end
  end
  return info
end

---@return integer? buf The current buffer, if it was adopted
local adopt_buffers = function(tab)
  local adopted_current
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local info = not index_of(buf) and adoptable_info(buf, tab)
    if info then
      state.counter = state.counter + 1
      add_item(buf, vim.b[buf].terminal_dock_name or (info.executable .. '-' .. state.counter), info.cwd)
      if buf == vim.api.nvim_get_current_buf() then adopted_current = buf end
      vim.bo[buf].buflisted = false
      vim.bo[buf].bufhidden = 'hide'
      attach_buf_keymaps(buf)
    end
  end
  return adopted_current
end

local adopt_terminals = function()
  prune_items()
  local tab = vim.api.nvim_get_current_tabpage()
  if is_valid_win(state.win) then
    -- The dock is open in another tabpage: leave this one's windows alone.
    if vim.api.nvim_win_get_tabpage(state.win) ~= tab then return end
    -- A file was opened in the dock window: it is an editor window now.
    if not index_of(vim.api.nvim_win_get_buf(state.win)) then
      vim.wo[state.win].winfixheight = false
      vim.wo[state.win].winbar = ''
      state.win = nil
    end
  end

  local adopted_current = adopt_buffers(tab)
  local windows = vim.tbl_filter(
    function(win) return index_of(vim.api.nvim_win_get_buf(win)) ~= nil and not is_float(win) end,
    vim.api.nvim_tabpage_list_wins(tab)
  )
  if #windows == 0 then return end

  record_prev_win()
  if not is_valid_win(state.win) then
    state.win = windows[#windows]
    state.active = index_of(vim.api.nvim_win_get_buf(state.win))
  end
  if adopted_current then
    state.active = index_of(adopted_current)
    vim.api.nvim_win_set_buf(state.win, adopted_current)
  end

  -- Leave an editor window to return to, even if only terminals were restored.
  if #windows == #vim.api.nvim_tabpage_list_wins(tab) then
    vim.cmd('topleft new')
    state.prev_win = vim.api.nvim_get_current_win()
  end
  configure_dock_win()
  for _, win in ipairs(windows) do
    if win ~= state.win then vim.api.nvim_win_close(win, false) end
  end

  local layout = vim.fn.winlayout()
  local bottom = layout[1] == 'col' and layout[2][#layout[2]]
  if not bottom or bottom[2] ~= state.win then
    vim.api.nvim_win_call(state.win, function()
      vim.cmd('wincmd J')
      vim.api.nvim_win_resize(0, -1, state.height)
    end)
  end
end

-- Tabs =======================================================================

local ensure_dock_win = function()
  adopt_terminals()
  if is_valid_win(state.win) then return end
  record_prev_win()
  vim.cmd('botright ' .. state.height .. 'split')
  state.win = vim.api.nvim_get_current_win()
end

local show_active_buf = function(enter_insert)
  prune_items()
  if #state.items == 0 then return end
  ensure_dock_win()
  local target = state.items[state.active].buf
  if vim.api.nvim_win_get_buf(state.win) ~= target then vim.api.nvim_win_set_buf(state.win, target) end
  vim.api.nvim_set_current_win(state.win)
  configure_dock_win()
  if enter_insert then vim.cmd('startinsert') end
end

local remove_buf_item = function(buf)
  local index = index_of(buf)
  if not index then return end
  table.remove(state.items, index)

  if index < state.active then state.active = state.active - 1 end
  state.active = math.max(1, math.min(state.active, #state.items))
  if is_valid_win(state.win) then
    if #state.items == 0 then
      pcall(close_dock_win, true)
    else
      vim.api.nvim_win_set_buf(state.win, state.items[state.active].buf)
      configure_dock_win()
    end
  end

  if vim.api.nvim_buf_is_valid(buf) then pcall(vim.api.nvim_buf_delete, buf, { force = true }) end
end

Config.Terminal.new = function()
  prune_items()
  local cwd = vim.fn.getcwd()
  ensure_dock_win()
  local buf = vim.api.nvim_create_buf(false, true)

  state.counter = state.counter + 1
  local shell = vim.fn.fnamemodify(vim.o.shell, ':t')
  add_item(buf, state.counter == 1 and shell or (shell .. '-' .. state.counter), cwd)
  state.active = #state.items

  vim.api.nvim_win_set_buf(state.win, buf)
  configure_dock_win()
  attach_buf_keymaps(buf)
  -- `term = true` turns the current buffer into the terminal: focus it first.
  vim.api.nvim_set_current_win(state.win)
  vim.fn.jobstart({ vim.o.shell }, { term = true, cwd = cwd })
  vim.cmd('startinsert')
end

Config.Terminal.hide = function()
  if not is_valid_win(state.win) then return end
  state.height = vim.api.nvim_win_get_height(state.win)
  close_dock_win(false)
end

Config.Terminal.open = function()
  adopt_terminals()
  if #state.items == 0 then return Config.Terminal.new() end
  show_active_buf(true)
end

Config.Terminal.toggle = function()
  adopt_terminals()
  if not is_valid_win(state.win) then return Config.Terminal.open() end
  if vim.api.nvim_get_current_win() == state.win then return Config.Terminal.hide() end
  record_prev_win()
  vim.api.nvim_set_current_win(state.win)
  vim.cmd('startinsert')
end

local switch_to = function(idx)
  prune_items()
  if #state.items == 0 then return end
  local was_term_mode = vim.fn.mode() == 't'
  state.active = ((idx - 1) % #state.items) + 1
  show_active_buf(was_term_mode)
end

Config.Terminal.next = function() switch_to(state.active + 1) end

Config.Terminal.prev = function() switch_to(state.active - 1) end

-- Also the click handler of the winbar tabs.
Config.Terminal.select = function(idx)
  prune_items()
  if idx >= 1 and idx <= #state.items then switch_to(idx) end
end

Config.Terminal.rename = function()
  prune_items()
  local cur = state.items[state.active]
  if not cur then return end
  vim.ui.input({ prompt = 'Terminal name: ', default = cur.name }, function(input)
    if not input or input == '' then return end
    cur.name = input
    vim.b[cur.buf].terminal_dock_name = input
    refresh_winbar()
  end)
end

Config.Terminal.close = function()
  prune_items()
  local cur = state.items[state.active]
  if cur then remove_buf_item(cur.buf) end
end

Config.Terminal.pick = function()
  adopt_terminals()
  if #state.items == 0 then return Config.Terminal.new() end
  local items = {}
  for i, item in ipairs(state.items) do
    local mark = i == state.active and '*' or ' '
    items[i] = {
      text = ('%s %d: %s  (%s)'):format(mark, i, item.name, vim.fn.fnamemodify(item.cwd, ':~')),
      idx = i,
    }
  end
  MiniPick.start({
    source = {
      name = 'Terminal tabs',
      items = items,
      choose = function(chosen)
        vim.schedule(function()
          state.active = chosen.idx
          show_active_buf(true)
        end)
      end,
    },
  })
end

Config.new_autocmd('WinResized', nil, function()
  if is_valid_win(state.win) then state.height = vim.api.nvim_win_get_height(state.win) end
end, 'Remember terminal dock height')

Config.new_autocmd('WinLeave', nil, record_prev_win, 'Track previous editor window for terminal dock')

-- Deferred, so that at startup sidekick has claimed its terminals first.
Config.new_autocmd(
  'SessionLoadPost',
  nil,
  function() Config.later(adopt_terminals) end,
  'Adopt restored terminals into the bottom dock'
)

Config.new_autocmd({ 'TermClose', 'BufWipeout' }, nil, function(ev)
  vim.schedule(function() remove_buf_item(ev.buf) end)
end, 'Remove the tab of a closed terminal')
