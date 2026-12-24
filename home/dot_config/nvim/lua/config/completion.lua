-- Two sources share Insert mode: the 'mini.completion' popup menu and the
-- `vim.lsp.inline_completion` ghost text. What arbitrates between them, or
-- patches either one, is here.

local M = {}

--- Upvalue `name` of function `fn`, if it is a table. Nil when an update renamed
--- it, so the patches below turn into no-ops.
local upvalue = function(fn, name)
  for i = 1, 20 do
    local key, value = debug.getupvalue(fn, i)
    if key == nil then return nil end
    if key == name and type(value) == 'table' then return value end
  end
end

-- Closes an unselected popup menu first. `false` moves the multi-step mapping on
-- to its next step, also on an error: a broken server must not break `<Tab>`.
local accept_with = function(on_accept)
  local pum = vim.fn.pumvisible() == 1
  local ok, accepted = pcall(vim.lsp.inline_completion.get, { on_accept = on_accept })
  if not (ok and accepted) then return false end
  return pum and '<C-e>' or ''
end

--- `on_accept` that shrinks the item to its next word.
local next_word = function(item)
  local ins = item.insert_text
  local text = type(ins) == 'table' and ins.value or ins
  if type(text) ~= 'string' or text == '' then return item end

  -- The text starts at `item.range`, often column 0, so it includes what is
  -- already before the cursor.
  local prefix_len = 0
  if item.range then
    local start_row, start_col = item.range:to_extmark()
    local cur = vim.api.nvim_win_get_cursor(0)
    if start_row == cur[1] - 1 and cur[2] > start_col then prefix_len = cur[2] - start_col end
  end
  local suffix = text:sub(prefix_len + 1)
  local chunk = suffix:match('^%s*[%w_]+%s*') or suffix:match('^%s*%S+%s*')
  if not chunk or chunk == '' then return item end

  local new_text = text:sub(1, prefix_len) .. chunk
  local accepted = vim.tbl_extend('force', item, {
    insert_text = type(ins) == 'table' and vim.tbl_extend('force', ins, { value = new_text }) or new_text,
  })

  -- Put the rest back with its range end at the new cursor, so rapid presses
  -- step word by word instead of waiting for a new server response.
  if #chunk < #suffix then
    local buf, full, range = vim.api.nvim_get_current_buf(), vim.deepcopy(ins), item.range
    vim.schedule(function()
      local completor = upvalue(vim.lsp.inline_completion.get, 'Completor')
      local comp = completor and completor.active and completor.active[buf]
      if not comp then return end
      if range then
        local cur = vim.api.nvim_win_get_cursor(0)
        range.end_row, range.end_col = cur[1] - 1, cur[2]
      end
      comp.current = {
        _index = item._index or 1,
        client_id = item.client_id,
        insert_text = full,
        range = range,
        _filter_text = item._filter_text,
        command = item.command,
      }
      pcall(comp.show, comp)
    end)
  end
  return accepted
end

local always = function() return true end
local ghost_text = { condition = always, action = function() return accept_with(nil) end }
local ghost_word = { condition = always, action = function() return accept_with(next_word) end }

local pmenu_selected_next = {
  condition = function() return vim.fn.pumvisible() == 1 and vim.fn.complete_info({ 'selected' }).selected ~= -1 end,
  action = function() return '<C-n>' end,
}

--- Call after `require('mini.keymap').setup()`.
M.map_keys = function()
  local map = MiniKeymap.map_multistep
  map('i', '<Tab>', { pmenu_selected_next, ghost_text, 'pmenu_next' })
  map('i', '<S-Tab>', { 'pmenu_prev' })
  map('i', '<CR>', { 'pmenu_accept', 'minipairs_cr' })
  map('i', '<BS>', { 'minipairs_bs' })
  -- Global, so a 'mini.snippets' session can take `<C-l>` over and give it back.
  map('i', '<M-Tab>', { ghost_word })
  map('i', '<C-l>', { 'minisnippets_next', ghost_word })
end

--- Accepting an item from an LSP client that has stopped since makes
--- 'mini.completion' throw: drop its edits and commands instead. Also pass the
--- lines of item docs through `map_doc`.
---@param map_doc fun(lines: string[]): string[]
M.patch_mini = function(map_doc)
  local H = upvalue(MiniCompletion.completefunc_lsp, 'H')
  if not H then return end

  local live = function(client_id) return client_id == nil or vim.lsp.get_client_by_id(client_id) ~= nil end
  for _, name in ipairs({ 'apply_text_edits', 'exec_command' }) do
    local original = H[name]
    if type(original) == 'function' then
      H[name] = function(client_id, ...)
        if live(client_id) then return original(client_id, ...) end
      end
    end
  end

  local normalize_item_doc = H.normalize_item_doc
  if type(normalize_item_doc) == 'function' then
    H.normalize_item_doc = function(...) return map_doc(normalize_item_doc(...)) end
  end
end

return M
