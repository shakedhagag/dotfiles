local host = require('config.host')

Config.Splits = {}

-- Moves the buffer into the new split instead of showing it in both: the
-- original window falls back to its alternate buffer, or an empty one.
Config.Splits.split_and_move = function(split_cmd)
  local orig_win = vim.api.nvim_get_current_win()
  local alt_buf = vim.fn.bufnr('#')
  vim.cmd(split_cmd)
  local new_win = vim.api.nvim_get_current_win()
  vim.api.nvim_set_current_win(orig_win)
  if alt_buf > 0 and vim.fn.buflisted(alt_buf) == 1 then
    vim.cmd('buffer ' .. alt_buf)
  else
    vim.cmd('enew')
  end
  vim.api.nvim_set_current_win(new_win)
end

-- Swaps buffers with the neighbouring window, one step at a time as in Zed;
-- `wincmd H`/`L` would jump to the outer edge.
---@param dir 'h'|'l'
Config.Splits.move_to_side = function(dir)
  if #vim.api.nvim_tabpage_list_wins(0) == 1 then
    Config.Splits.split_and_move(dir == 'l' and 'vsplit' or 'leftabove vsplit')
    return
  end
  local cur_win = vim.api.nvim_get_current_win()
  vim.cmd('wincmd ' .. dir)
  local neighbor_win = vim.api.nvim_get_current_win()
  if neighbor_win == cur_win then return end
  local cur_buf = vim.api.nvim_win_get_buf(cur_win)
  local neighbor_buf = vim.api.nvim_win_get_buf(neighbor_win)
  -- The cursor and scroll position travel with their buffer.
  local cur_view = vim.api.nvim_win_call(cur_win, vim.fn.winsaveview)
  local neighbor_view = vim.api.nvim_win_call(neighbor_win, vim.fn.winsaveview)

  vim.api.nvim_win_set_buf(cur_win, neighbor_buf)
  vim.api.nvim_win_set_buf(neighbor_win, cur_buf)
  vim.api.nvim_win_call(cur_win, function() vim.fn.winrestview(neighbor_view) end)
  vim.api.nvim_win_call(neighbor_win, function() vim.fn.winrestview(cur_view) end)

  vim.api.nvim_set_current_win(neighbor_win)
end

local dir_names = { h = 'left', j = 'down', k = 'up', l = 'right' }

-- At a split edge the host focuses its neighbouring pane: Rex and Herdr pass
-- `<C-hjkl>` through while Neovim is focused. Terminal mode is restored there,
-- so the shell or agent is not left in Normal mode.
---@param wincmd 'h'|'j'|'k'|'l'
Config.Splits.navigate = function(wincmd)
  local was_term = vim.fn.mode() == 't'
  if was_term then vim.cmd('stopinsert') end

  local prev_win = vim.api.nvim_get_current_win()
  vim.cmd('wincmd ' .. wincmd)
  if vim.api.nvim_get_current_win() ~= prev_win then return end

  if was_term then vim.cmd('startinsert') end

  host.focus(dir_names[wincmd])
end

-- Moves the window's right/bottom border when a window lies past it, else its
-- left/top one: the same rule as Rex's `resize` action. With no split on that
-- axis, the host resizes its pane.
---@param dir 'h'|'j'|'k'|'l'
Config.Splits.resize = function(dir)
  local horizontal = dir == 'h' or dir == 'l'
  local before, after = horizontal and 'h' or 'k', horizontal and 'l' or 'j'
  local cur = vim.fn.winnr()
  local has_before, has_after = vim.fn.winnr(before) ~= cur, vim.fn.winnr(after) ~= cur

  if not (has_before or has_after) then
    host.resize(dir_names[dir])
    return
  end

  local grow = (dir == after) == has_after
  local step = horizontal and 5 or 3
  vim.cmd((horizontal and 'vertical ' or '') .. 'resize ' .. (grow and '+' or '-') .. step)
end
