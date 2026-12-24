-- Sends editor context to an agent through one of two adapters ("agent
-- adapter", "attach" and "send" are defined in CONTEXT.md): the host's agent
-- panes ('lua/config/host.lua') or sidekick's CLI chat ('45_sidekick.lua').

-- Context, as Markdown =======================================================

local function relative_path()
  local path = vim.api.nvim_buf_get_name(0)
  if path == '' then return nil end
  return vim.fn.fnamemodify(path, ':.')
end

local function file_message()
  local path = relative_path()
  if path then return ('Look at `%s`.'):format(path) end
end

local function location_message()
  local path = relative_path() or '[scratch]'
  return ('Look at `%s` around line %d.'):format(path, vim.fn.line('.'))
end

local function selection_message()
  local path = relative_path() or '[scratch]'
  local selection = table.concat(Config.visual_selection(), '\n')
  if selection ~= '' then return ('In `%s`:\n\n```\n%s\n```'):format(path, selection) end
end

local function symbol_message()
  local symbol = require('config.symbol').describe()
  if not symbol then
    vim.notify('No LSP symbol at the cursor; using the line instead', vim.log.levels.INFO)
    return location_message()
  end
  return ('Look at %s, around line %d.'):format(symbol, vim.fn.line('.'))
end

-- Sidekick's renderers work in every host, whichever adapter sends the text.
local function sidekick_message(msg, empty)
  local ok, context = pcall(require, 'sidekick.cli.context')
  if not ok then return vim.notify('sidekick.nvim is not loaded', vim.log.levels.WARN) end
  local text = context.get():render({ msg = msg, this = false })
  if text and text ~= '' then return text end
  vim.notify(empty, vim.log.levels.INFO)
end

local function quickfix_message()
  return sidekick_message('Look at these quickfix entries:\n{quickfix}', 'The quickfix list is empty')
end

local function diagnostics_message()
  return sidekick_message('Look at these diagnostics:\n{diagnostics}', 'No diagnostics in this buffer')
end

-- Dispatcher =================================================================

local host = require('config.host')
local adapters = {}

Config.Agent = {}

Config.Agent.register = function(name, adapter) adapters[name] = adapter end

Config.Agent.active_adapter = function()
  local sidekick = adapters.sidekick
  if host.agent_panes_only() then return host.agent end
  -- The agent on screen wins: an open chat, then a host pane. With neither,
  -- sidekick opens its chat.
  if not (sidekick and sidekick.visible()) and host.has_agents() then return host.agent end
  return sidekick
end

local function with_adapter(fn)
  local adapter = Config.Agent.active_adapter()
  if not adapter then return vim.notify('No agent adapter available', vim.log.levels.WARN) end
  fn(adapter)
end

Config.Agent.focus = function()
  with_adapter(function(a) a.focus() end)
end

Config.Agent.attach = function(text, what)
  with_adapter(function(a) a.attach(text, what) end)
end

Config.Agent.send = function(text, what)
  with_adapter(function(a) a.send(text, what) end)
end

Config.Agent.prompt = function()
  vim.ui.input({ prompt = 'Prompt agent: ' }, function(text)
    if text and text ~= '' then Config.Agent.send(text, 'prompt') end
  end)
end

-- Mappings ===================================================================

vim.keymap.set('n', '<Leader>aa', Config.Agent.focus, { desc = 'Focus agent' })
vim.keymap.set('n', '<D-r>', Config.Agent.focus, { desc = 'Focus agent' })
vim.keymap.set('n', '<Leader>ap', Config.Agent.prompt, { desc = 'Prompt agent' })

-- `<Leader>a<key>` attaches the context, `<Leader>a<KEY>` sends it.
local function map_context(mode, key, what, get_message)
  local map = function(lhs, verb, act)
    vim.keymap.set(mode, '<Leader>a' .. lhs, function()
      local message = get_message()
      if message then act(message, what) end
    end, { desc = ('%s %s to agent'):format(verb, what) })
  end
  map(key, 'Attach', Config.Agent.attach)
  map(key:upper(), 'Send', Config.Agent.send)
end

map_context('n', 'f', 'file', file_message)
map_context('n', 't', 'location', location_message)
map_context('n', 's', 'symbol', symbol_message)
map_context('n', 'q', 'quickfix', quickfix_message)
map_context('n', 'd', 'diagnostics', diagnostics_message)
map_context('x', 'v', 'selection', selection_message)
