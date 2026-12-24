-- Sidekick provides Next Edit Suggestions (Normal-mode `<Tab>`) and the CLI
-- chat that '44_agent.lua' uses as an agent adapter.

local term = require('config.term')
-- Inside Herdr its agent panes replace the chat, so everything about the chat
-- window is skipped.
local panes_only = require('config.host').agent_panes_only()

-- Restored chats belong to sidekick, not the terminal dock. The rest of its
-- tools are claimed once it loads.
term.claim({ 'opencode', 'claude', 'codex' })

--- Sidekick tool name by command executable (`claude` -> 'claude').
local tool_by_executable = function(SConfig)
  local map = {}
  for _, tool in pairs(SConfig.tools()) do
    if tool.cmd and tool.cmd[1] then map[vim.fn.fnamemodify(tool.cmd[1], ':t')] = tool.name end
  end
  return map
end

-- The chat opens with 'winfixwidth', so Neovim takes its columns from the
-- adjacent window only. Equalize the rest whenever it opens or closes, by
-- window id so that `q` and `:q` count too.
local sidekick_wins = {}

local equalize = function()
  vim.schedule(function()
    if #vim.api.nvim_tabpage_list_wins(0) > 1 then vim.cmd('wincmd =') end
  end)
end

-- Sidekick tracks chats only in memory, so it does not know one restored from
-- a session: toggling would start a duplicate. Attach live ones by their
-- command, and with `cleanup` drop dead ones. There is no public API for this,
-- so every step is guarded: a sidekick update can only turn it into a no-op.
---@param opts? { cleanup?: boolean }
local adopt_orphans = function(opts)
  local ok_t, Terminal = pcall(require, 'sidekick.cli.terminal')
  local ok_s, Session = pcall(require, 'sidekick.cli.session')
  local ok_c, SConfig = pcall(require, 'sidekick.config')
  if not (ok_t and ok_s and ok_c) or SConfig.cli == nil then return end
  if not pcall(Session.setup) then return end

  local tracked = {} -- Tool names and buffers
  for _, t in pairs(Terminal.terminals) do
    if t.tool and t.tool.name then tracked[t.tool.name] = true end
    if t.buf then tracked[t.buf] = true end
  end

  local attach = function(buf, tool_name)
    local win = vim.fn.win_findbuf(buf)[1]
    local t = Terminal.new({ tool = tool_name, cwd = vim.fn.getcwd(), backend = 'terminal' })
    t.buf = buf
    t.win = win
    if win then sidekick_wins[win] = true end
    t.job = vim.b[buf].terminal_job_id
    t.pids = { vim.fn.jobpid(t.job) }
    t.started = true
    t.timer = vim.uv.new_timer()
    t:bo()
    t:keys()
    if win then t:wo() end
    t:on_ready()
    Session.attach(t)
    tracked[tool_name] = true
  end

  local drop = function(buf)
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      pcall(vim.api.nvim_win_close, win, true)
    end
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
    equalize()
  end

  local tool_names = tool_by_executable(SConfig)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local info = term.info(buf)
    local tool_name = info and tool_names[info.executable]
    if tool_name and not tracked[tool_name] and not tracked[buf] then
      if info.running then
        pcall(attach, buf, tool_name)
      elseif opts and opts.cleanup then
        drop(buf)
      end
    end
  end
end

-- In Normal mode the wheel would scroll Neovim's buffer, not the chat's TUI.
local forward_wheel = function(key)
  return {
    key,
    function()
      local over_chat = vim.api.nvim_get_current_win() == vim.fn.getmousepos().winid
      return over_chat and '<Cmd>startinsert<CR>' .. key or ''
    end,
    mode = 'n',
    expr = true,
    desc = 'Forward wheel to agent',
  }
end

if not panes_only then
  Config.new_autocmd('BufWinEnter', nil, function(ev)
    if vim.bo[ev.buf].filetype ~= 'sidekick_terminal' then return end
    for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
      sidekick_wins[win] = true
    end
    equalize()
  end, 'Equalize splits after sidekick opens')

  Config.new_autocmd('WinClosed', nil, function(ev)
    local win = tonumber(ev.match)
    if win == nil or not sidekick_wins[win] then return end
    sidekick_wins[win] = nil
    equalize()
  end, 'Equalize splits after sidekick closes')

  -- So `<D-r>` and `q` work in a restored chat before the first toggle. No-ops
  -- until sidekick loads; `with_chat` below adopts again on each press.
  Config.new_autocmd('SessionLoadPost', nil, function() adopt_orphans() end, 'Adopt restored sidekick chat')
  Config.new_autocmd('BufEnter', nil, function(ev)
    if vim.bo[ev.buf].buftype == 'terminal' then adopt_orphans() end
  end, 'Adopt restored sidekick chat on enter')
end

Config.later(function()
  vim.pack.add({ 'https://github.com/folke/sidekick.nvim' })

  require('sidekick').setup({
    cli = {
      -- Added to sidekick's built-in prompts (`<Leader>aP`).
      prompts = {
        find_bugs = 'Find bugs in {this}. For each bug give the file and line.',
        simplify = 'Simplify {this} without changing its behavior.',
        -- An opencode command (`~/.config/opencode/command/`); `{this}` becomes
        -- its `$ARGUMENTS`.
        create_pr = '/create-pr {this}',
        explain_symbol = 'Explain {symbol}.',
        symbol = '{symbol}',
      },
      -- `ctx.win` is the code window, even from inside the chat.
      context = {
        symbol = function(ctx) return require('config.symbol').describe(ctx.win) end,
      },
      win = {
        keys = {
          hide_cmd_r = { '<D-r>', 'hide', mode = 'nt', desc = 'Hide sidekick chat' },
          wheel_up = forward_wheel('<ScrollWheelUp>'),
          wheel_down = forward_wheel('<ScrollWheelDown>'),
        },
      },
    },
  })

  term.claim(vim.tbl_keys(tool_by_executable(require('sidekick.config'))))

  -- Repair Copilot's edit ranges before sidekick shows them. `_handler` is
  -- private, but looked up on every response, so wrapping it takes effect.
  local repair = require('config.nes_repair')
  local Nes = require('sidekick.nes')
  local nes_handler = Nes._handler
  if type(nes_handler) == 'function' then
    Nes._handler = function(err, res, ctx)
      local client = ctx and vim.lsp.get_client_by_id(ctx.client_id)
      if not err and client and type(res) == 'table' and type(res.edits) == 'table' then
        for _, edit in ipairs(res.edits) do
          pcall(repair.edit, edit, client.offset_encoding)
        end
      end
      return nes_handler(err, res, ctx)
    end
  end

  -- Copilot re-indents inline completions to the buffer's style, but not next
  -- edits. So once one is applied, format the buffer in the same undo step, or
  -- undo the edit when it added syntax errors.
  local before -- the buffer as `<Tab>` found it

  -- Falls back to `<C-i>`: it is the same keycode as `<Tab>`, so this mapping
  -- shadows the jumplist.
  vim.keymap.set('n', '<Tab>', function()
    local buf = vim.api.nvim_get_current_buf()
    before = { buf = buf, seq = vim.fn.undotree(buf).seq_cur, errors = repair.buf_errors(buf) }
    if require('sidekick').nes_jump_or_apply() then return end
    before = nil
    return '<C-i>'
  end, { expr = true, desc = 'Goto/Apply Next Edit Suggestion' })

  Config.new_autocmd('User', 'SidekickNesDone', function(ev)
    local buf, prev = ev.data and ev.data.buffer, before
    before = nil
    if not (prev and prev.buf == buf and vim.api.nvim_buf_is_valid(buf)) then return end

    local errors = prev.errors and repair.buf_errors(buf)
    if errors and errors > prev.errors then
      -- Undo only when the suggestion is still the latest change.
      if vim.fn.undotree(buf).seq_cur == prev.seq + 1 then
        vim.api.nvim_buf_call(buf, function() vim.cmd('silent undo') end)
        vim.notify('Reverted the next edit suggestion: it added a syntax error (<C-r> keeps it)', vim.log.levels.WARN)
      else
        vim.notify('The next edit suggestion added a syntax error', vim.log.levels.WARN)
      end
      return
    end

    if Config.conform_ready then
      require('conform').format({ bufnr = buf, async = true, quiet = true, undojoin = true })
    end
  end, 'Format or revert an accepted next edit suggestion')

  local cli = require('sidekick.cli')

  local with_chat = function(fn)
    return function(...)
      adopt_orphans({ cleanup = true })
      return fn(...)
    end
  end

  Config.Agent.register('sidekick', {
    visible = function()
      return vim
        .iter(vim.api.nvim_tabpage_list_wins(0))
        :any(function(win) return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'sidekick_terminal' end)
    end,
    focus = with_chat(function() cli.toggle() end),
    -- `cli.send` also focuses the chat; a `cli.focus()` after it would toggle
    -- the focus straight back to the code.
    attach = with_chat(function(text) cli.send({ msg = text, submit = false }) end),
    send = with_chat(function(text) cli.send({ msg = text, submit = true }) end),
  })

  if panes_only then return end

  local map = function(mode, lhs, fn, desc) vim.keymap.set(mode, lhs, with_chat(fn), { desc = desc }) end
  map({ 'n', 'x' }, '<Leader>ao', function() cli.toggle({ name = 'opencode' }) end, 'Opencode toggle')
  map({ 'n', 'x' }, '<Leader>ac', function() cli.toggle({ name = 'claude' }) end, 'Claude toggle')
  map({ 'n', 'x' }, '<Leader>ax', function() cli.toggle({ name = 'codex' }) end, 'Codex toggle')
  map({ 'n', 'x' }, '<Leader>aP', function() cli.prompt() end, 'AI prompt library')
  map('n', '<Leader>al', function() cli.select({ filter = { installed = true } }) end, 'AI CLI select')
end)
