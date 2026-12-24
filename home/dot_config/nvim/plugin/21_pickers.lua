-- How the pickers behind '20_keymaps.lua' are built. Snacks loads later, so
-- touch it only inside functions.

Config.Pickers = {}

Config.Pickers.buffers = function()
  Snacks.picker.buffers({
    current = true,
    hidden = false,
    win = { input = { keys = { ['<C-d>'] = { 'bufdelete', mode = { 'n', 'i' } } } } },
  })
end

-- Reads the buffers, not the files, so unsaved edits are found too.
Config.Pickers.buffer_lines = function()
  local items = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and vim.api.nvim_buf_is_loaded(buf) then
      local file = vim.api.nvim_buf_get_name(buf)
      for lnum, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        items[#items + 1] = { buf = buf, file = file, pos = { lnum, 0 }, line = line, text = file .. ' ' .. line }
      end
    end
  end
  Snacks.picker({ title = 'Lines (all buffers)', items = items, format = 'file' })
end

-- `follow`: chezmoi's files under '~/.config' are symlinks, which rg skips.
Config.Pickers.files_all = function()
  Snacks.picker.files({ title = 'Files (all)', hidden = true, ignored = true, follow = true, exclude = { '.git' } })
end

local keymap_modes = {
  n = 'Normal',
  v = 'Visual',
  x = 'Visual',
  s = 'Select',
  o = 'Operator-pending',
  i = 'Insert',
  c = 'Command',
  t = 'Terminal',
  [' '] = 'Normal+Visual',
  ['!'] = 'Insert+Command',
}

-- The API returns lhs with the leaders expanded (`<Space>gpr`, `\ca`); show
-- them as they are written in the config.
local keymap_lhs = function(lhs)
  local key = Snacks.util.normkey(lhs)
  local under = function(name, leader)
    leader = Snacks.util.normkey(leader or '\\')
    if leader ~= '' and key:sub(1, #leader) == leader then return name .. key:sub(#leader + 1) end
  end
  return under('<Leader>', vim.g.mapleader) or under('<LocalLeader>', vim.g.maplocalleader) or key
end

local defined_at = function(callback)
  local info = debug.getinfo(callback, 'S')
  if info.what ~= 'Lua' then return end
  local config, runtime = vim.fn.stdpath('config'), vim.env.VIMRUNTIME
  local file = info.source:gsub('^@', ''):gsub('^vim/', runtime .. '/lua/vim/')
  if vim.startswith(file, config .. '/') then
    file = file:sub(#config + 2)
  elseif vim.startswith(file, runtime .. '/') then
    file = 'runtime/' .. file:sub(#runtime + 2)
  else
    file = vim.fn.fnamemodify(file, ':~:.')
  end
  return ('%s:%d'):format(file, info.linedefined)
end

-- Previews a description of the mapping instead of its defining code.
Config.Pickers.keymaps = function()
  Snacks.picker.keymaps({
    preview = function(ctx)
      local km = ctx.item.item --[[@as vim.api.keyset.get_keymap]]
      local runs = km.callback and 'Lua function' or km.rhs ~= '' and km.rhs or nil
      if km.expr == 1 and runs then runs = runs .. ' (expr)' end
      local rows = {
        { 'Keys', keymap_lhs(km.lhs) },
        { 'Mode', keymap_modes[km.mode] or km.mode },
        { 'Scope', (km.buffer or 0) > 0 and 'Buffer-local' or 'Global' },
        { 'Does', km.desc or '(no description)' },
        { 'Runs', runs },
        { 'From', km.callback and defined_at(km.callback) },
      }
      local lines = {}
      for _, row in ipairs(rows) do
        if row[2] then lines[#lines + 1] = string.format('%-5s %s', row[1], row[2]) end
      end
      ctx.preview:reset()
      ctx.preview:set_title(rows[1][2])
      ctx.preview:set_lines(lines)
      ctx.preview:highlight({ ft = 'vim' })
    end,
  })
end

local frontend_or_cwd = function() return Config.frontend() or vim.fn.getcwd() end

Config.Pickers.frontend_files = function() Snacks.picker.files({ title = 'Files (frontend)', cwd = frontend_or_cwd() }) end

Config.Pickers.frontend_grep = function() Snacks.picker.grep({ title = 'Grep (frontend)', cwd = frontend_or_cwd() }) end

-- `cwd`: nil for the current directory, '' for every visit.
Config.Pickers.visits = function(cwd, filter, title)
  local items = {}
  local sort = MiniVisits.gen_sort.default({ recency_weight = 1 })
  for i, path in ipairs(MiniVisits.list_paths(cwd, { filter = filter, sort = sort })) do
    items[i] = { file = path, text = path }
  end
  Snacks.picker({
    title = title or 'Visited files',
    items = items,
    format = 'file',
    sort = { fields = { 'score:desc', 'idx' } },
    matcher = { sort_empty = false },
  })
end

-- `current_file` compares resolved paths; a fuzzy query could match siblings.
Config.Pickers.git_diff = function(opts, current_file)
  opts = vim.deepcopy(opts or {})
  if current_file then
    local file = vim.api.nvim_buf_get_name(0)
    if file == '' or vim.bo.buftype ~= '' then
      vim.notify('No file in the current buffer', vim.log.levels.WARN)
      return
    end
    local resolved = vim.uv.fs_realpath(file) or file
    opts.transform = function(item)
      -- The Git finder also forwards transforms to raw process-output lines.
      if item.file then
        local path = Snacks.picker.util.path(item)
        return path == file or (path and vim.uv.fs_realpath(path) == resolved) or false
      end
    end
  end
  return Snacks.picker.git_diff(opts)
end

-- Enter shows the commit; Snacks' default checks it out.
Config.Pickers.git_log = function(current_file)
  local opts = {
    confirm = function(picker, item)
      picker:close()
      if item then vim.schedule(function() vim.cmd('Git show ' .. item.commit) end) end
    end,
  }
  if current_file then
    Snacks.picker.git_log_file(opts)
  else
    Snacks.picker.git_log(opts)
  end
end

-- 'mini.completion' runs in the prompt too. While its menu is open Neovim
-- fires `TextChangedP` instead of the `TextChangedI` Snacks refilters on, so
-- forward it, to the picker's own augroup only.
Config.new_autocmd('FileType', 'snacks_picker_input', function(ev)
  vim.api.nvim_create_autocmd('TextChangedP', {
    buf = ev.buf,
    desc = 'Refilter picker while completing',
    callback = function()
      for _, picker in ipairs(Snacks.picker.get({ tab = false })) do
        local win = picker.input.win
        if win.buf == ev.buf and win.augroup then
          vim.api.nvim_exec_autocmds('TextChangedI', { group = win.augroup, buf = ev.buf })
        end
      end
    end,
  })
end, 'Refilter picker while completing')

-- `<C-n>`/`<C-p>`/`<CR>` drive that menu while it is open, else the picker.
local feed = function(keys) vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), 'n', false) end
local pum_or = function(keys, action)
  return function(picker)
    if vim.fn.pumvisible() == 1 then return feed(keys) end
    picker:action(action)
  end
end
Config.Pickers.prompt_actions = {
  pum_next = pum_or('<C-n>', 'list_down'),
  pum_prev = pum_or('<C-p>', 'list_up'),
  pum_confirm = function(picker)
    if vim.fn.pumvisible() == 1 and vim.fn.complete_info({ 'selected' }).selected ~= -1 then return feed('<C-y>') end
    picker:action('confirm')
  end,
}
Config.Pickers.prompt_keys = {
  ['<C-n>'] = { 'pum_next', mode = { 'i' } },
  ['<C-p>'] = { 'pum_prev', mode = { 'i' } },
  ['<CR>'] = { 'pum_confirm', mode = { 'i' } },
}

-- Snacks' `vim.ui.select`, minus code actions whose LSP client has stopped:
-- formatting or applying one throws.
local is_applicable = function(action)
  local client_id = type(action) == 'table' and action.ctx and action.ctx.client_id
  return not client_id or vim.lsp.get_client_by_id(client_id) ~= nil
end
Config.Pickers.setup_select = function()
  local select = require('snacks.picker').select
  vim.ui.select = function(items, opts, on_choice)
    if not (opts and opts.kind == 'codeaction') then return select(items, opts, on_choice) end

    items = vim.tbl_filter(is_applicable, items)
    if #items == 0 then return vim.notify('No code actions available', vim.log.levels.INFO) end

    local format = opts.format_item
    if format then
      opts = vim.tbl_extend('force', opts, {
        format_item = function(item)
          local ok, text = pcall(format, item)
          if ok and type(text) == 'string' then return text end
          return (type(item) == 'table' and item.action and item.action.title) or tostring(item)
        end,
      })
    end
    return select(items, opts, function(choice, idx)
      if is_applicable(choice) then return on_choice(choice, idx) end
      vim.notify('LSP client restarted before code action could be applied', vim.log.levels.WARN)
    end)
  end
end
