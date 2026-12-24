-- The symbol around the cursor, as the language server sees it, for agents.

local M = {}

local METHOD = 'textDocument/documentSymbol'
local TIMEOUT_MS = 3000 -- a cold lua_ls takes ~1.5 s for the first request; warm ~10 ms

local function_kinds = { Function = true, Method = true, Constructor = true }
-- Not declarations: lua_ls reports `if` blocks as Package and table values as
-- String, Number, and so on.
-- stylua: ignore
local skip_kinds = {
  Package = true, String = true, Number = true, Boolean = true, Array = true,
  Null = true, Key = true, TypeParameter = true,
}

-- Plain kind names: 'mini.icons' prepends an icon to the protocol table's.
local kind_of = function(s) return (vim.lsp.protocol.SymbolKind[s.kind] or ''):match('(%a+)$') end

local contains = function(range, pos)
  local s, e = range.start, range['end']
  return (pos.line > s.line or (pos.line == s.line and pos.character >= s.character))
    and (pos.line < e.line or (pos.line == e.line and pos.character <= e.character))
end

-- `SymbolInformation[]`: the containing symbol that starts last.
local find_in_list = function(symbols, pos)
  local best
  for _, s in ipairs(symbols) do
    local range = s.location.range
    local starts_later = not best or range.start.line >= best.location.range.start.line
    if starts_later and contains(range, pos) and not skip_kinds[kind_of(s)] then best = s end
  end
  if not best then return nil end
  local container = best.containerName
  local name = container and container ~= '' and (container .. '.' .. best.name) or best.name
  return { name = name, kind = kind_of(best), range = best.location.range }
end

-- `DocumentSymbol[]`: descend through the symbols around the cursor and join
-- their names, `Class.method` or `function > nested_function`. Inside a function
-- only callables and classes count, so a local variable reports its function.
local find_in_tree = function(symbols, pos)
  local found, path, in_function = nil, '', false
  while symbols do
    local inner = vim.iter(symbols):find(function(s) return s.range and contains(s.range, pos) end)
    if not inner then break end
    local kind = kind_of(inner)
    if not skip_kinds[kind] and (not in_function or function_kinds[kind] or kind == 'Class') then
      if path == '' or vim.startswith(inner.name, path .. '.') then
        path = inner.name
      else
        path = path .. (in_function and ' > ' or '.') .. inner.name
      end
      found = { name = path, kind = kind, range = inner.range }
      in_function = in_function or function_kinds[kind] == true
    end
    symbols = inner.children
  end
  return found
end

--- E.g. "method `Foo.bar` in `src/foo.ts` (lines 3-9)", or nil. Synchronous, as
--- sidekick's context functions are.
---@param win? integer default: current window
---@return string?
M.describe = function(win)
  win = win or vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local client = vim.lsp.get_clients({ bufnr = buf, method = METHOD })[1]
  if not client then return nil end

  local params = { textDocument = vim.lsp.util.make_text_document_params(buf) }
  local response = client:request_sync(METHOD, params, TIMEOUT_MS, buf)
  local result = response and not response.err and response.result
  if type(result) ~= 'table' or #result == 0 then return nil end

  local find = result[1].location and find_in_list or find_in_tree
  local symbol = find(result, vim.lsp.util.make_position_params(win, client.offset_encoding).position)
  if not symbol then return nil end

  local name = vim.api.nvim_buf_get_name(buf)
  local path = name == '' and '[scratch]' or vim.fn.fnamemodify(name, ':.')
  local first, last = symbol.range.start.line + 1, symbol.range['end'].line + 1
  local span = first == last and ('line ' .. first) or string.format('lines %d-%d', first, last)
  return string.format('%s `%s` in `%s` (%s)', (symbol.kind or 'symbol'):lower(), symbol.name, path, span)
end

return M
