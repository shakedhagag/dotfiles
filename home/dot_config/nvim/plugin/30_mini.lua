local now, now_if_args, later = Config.now, Config.now_if_args, Config.later

now(function()
  require('mini.basics').setup({
    options = { basic = false }, -- They are set in '10_options.lua'
    mappings = {
      windows = false, -- `Config.Splits.navigate` and 'dial.nvim' own these keys
      move_with_alt = true,
      search = true,
    },
  })
  -- 'yanky.nvim' owns these.
  pcall(vim.keymap.del, { 'n', 'x' }, 'gp')
  pcall(vim.keymap.del, { 'n', 'x' }, 'gP')
end)

now(function()
  -- Icon by filetype, not by extension, for these.
  local ext3_blocklist = { scm = true, txt = true, yml = true }
  local ext4_blocklist = { json = true, yaml = true }
  require('mini.icons').setup({
    use_file_extension = function(ext, _) return not (ext3_blocklist[ext:sub(-3)] or ext4_blocklist[ext:sub(-4)]) end,
  })

  later(MiniIcons.mock_nvim_web_devicons)
  later(MiniIcons.tweak_lsp_kind)
end)

now(function() require('mini.notify').setup() end)
now(function() require('mini.sessions').setup() end)
now(function() require('mini.starter').setup() end)
now(function() require('config.statusline').setup() end)

now_if_args(function()
  -- Hide 'Text' candidates and show snippets last.
  local process_items_opts = { kind_priority = { Text = -1, Snippet = 99 } }
  local process_items = function(items, base)
    return MiniCompletion.default_process_items(items, base, process_items_opts)
  end
  require('mini.completion').setup({
    lsp_completion = {
      source_func = 'omnifunc', -- Leaves `<C-u>` free
      auto_setup = false,
      process_items = process_items,
    },
  })

  -- Draw icon previews in the `K` float and in the completion `Info` float.
  local expand_previews = require('config.svg_preview').expand
  local orig_open_preview = vim.lsp.util.open_floating_preview
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.lsp.util.open_floating_preview = function(contents, syntax, opts)
    if syntax == 'markdown' then contents = expand_previews(contents) end
    return orig_open_preview(contents, syntax, opts)
  end
  require('config.completion').patch_mini(expand_previews)

  local on_attach = function(ev) vim.bo[ev.buf].omnifunc = 'v:lua.MiniCompletion.completefunc_lsp' end
  Config.new_autocmd('LspAttach', nil, on_attach, "Set 'omnifunc'")

  -- Else an open menu keeps showing the detached server's items.
  local stop_completion = function()
    if vim.fn.pumvisible() == 1 then MiniCompletion.stop() end
  end
  Config.new_autocmd('LspDetach', nil, stop_completion, 'Stop completion on LSP detach')

  vim.lsp.config('*', { capabilities = MiniCompletion.get_lsp_capabilities() })
end)

now_if_args(function()
  require('mini.misc').setup()
  MiniMisc.setup_auto_root()
  MiniMisc.setup_restore_cursor()
  MiniMisc.setup_termbg_sync()
end)

-- Modules used with their defaults. 'mini.ai' and 'mini.hipatterns' below need
-- 'mini.extra'.
for _, name in ipairs({
  'extra',
  'align',
  'bufremove',
  'cmdline',
  'comment',
  'cursorword',
  'git',
  'input',
  'jump',
  'jump2d',
  'move',
  'splitjoin',
  'trailspace',
  'visits',
}) do
  later(function() require('mini.' .. name).setup() end)
end

later(function()
  local ai = require('mini.ai')
  ai.setup({
    custom_textobjects = {
      B = MiniExtra.gen_ai_spec.buffer(),
      F = ai.gen_spec.treesitter({ a = '@function.outer', i = '@function.inner' }),
    },
    -- Reach the next or last textobject only when asked (`cin)`, `cil)`).
    search_method = 'cover',
  })
end)

later(function()
  require('mini.bracketed').setup({
    indent = { suffix = '' }, -- Owned by 'mini.indentscope'
    yank = { suffix = '' }, -- Owned by 'yanky.nvim'
  })
end)

later(function()
  local miniclue = require('mini.clue')
  -- stylua: ignore
  miniclue.setup({
    clues = {
      Config.leader_group_clues,
      miniclue.gen_clues.builtin_completion(),
      miniclue.gen_clues.g(),
      miniclue.gen_clues.marks(),
      miniclue.gen_clues.registers(),
      miniclue.gen_clues.square_brackets(),
      miniclue.gen_clues.windows({ submode_resize = true }),
      miniclue.gen_clues.z(),
    },
    triggers = {
      { mode = { 'n', 'x' }, keys = '<Leader>' },
      { mode =   'n',        keys = '\\' },       -- mini.basics
      { mode = { 'n', 'x' }, keys = '[' },        -- mini.bracketed
      { mode = { 'n', 'x' }, keys = ']' },
      { mode =   'i',        keys = '<C-x>' },    -- Built-in completion
      { mode = { 'n', 'x' }, keys = 'g' },
      { mode = { 'n', 'x' }, keys = "'" },        -- Marks
      { mode = { 'n', 'x' }, keys = '`' },
      { mode = { 'n', 'x' }, keys = '"' },        -- Registers
      { mode = { 'i', 'c' }, keys = '<C-r>' },
      { mode =   'n',        keys = '<C-w>' },
      { mode = { 'n', 'x' }, keys = 's' },        -- mini.surround
      { mode = { 'n', 'x' }, keys = 'z' },
    },
  })

  local ensure_clue_triggers = function(ev) miniclue.ensure_buf_triggers(ev.buf) end
  Config.new_autocmd('LspAttach', nil, ensure_clue_triggers, 'Ensure clue triggers in buffer')
end)

later(function()
  require('mini.diff').setup({
    -- With 'number' set, the default style colors line numbers instead.
    view = {
      style = 'sign',
      signs = { add = '▍', change = '▍', delete = '▍' },
    },
    options = { wrap_goto = true },
    mappings = { goto_prev = '', goto_next = '' }, -- See '20_keymaps.lua'
  })
end)

later(function()
  local hipatterns = require('mini.hipatterns')
  local hi_words = MiniExtra.gen_highlighter.words
  hipatterns.setup({
    highlighters = {
      fixme = hi_words({ 'FIXME' }, 'MiniHipatternsFixme'),
      hack = hi_words({ 'HACK' }, 'MiniHipatternsHack'),
      todo = hi_words({ 'TODO' }, 'MiniHipatternsTodo'),
      note = hi_words({ 'NOTE' }, 'MiniHipatternsNote'),
      hex_color = hipatterns.gen_highlighter.hex_color(),
    },
  })
end)

-- The same character as the Snacks guides it draws over.
later(function() require('mini.indentscope').setup({ symbol = '│' }) end)

later(function()
  require('mini.keymap').setup()
  require('config.completion').map_keys()
end)

later(function()
  local operators = require('mini.operators')
  -- Replace is mapped by hand: `grr` lists LSP references ('20_keymaps.lua').
  -- An empty prefix also keeps the built-in `gr*` maps, so drop the ones that
  -- would delay `gr`.
  operators.setup({ replace = { prefix = '' } })
  for _, lhs in ipairs({ 'grn', 'grt', 'grx' }) do
    pcall(vim.keymap.del, 'n', lhs)
  end
  operators.make_mappings('replace', { textobject = 'gr', line = '', selection = 'gr' })

  -- Exchange (`gx`) this argument with the last or next one ('mini.ai').
  vim.keymap.set('n', '(', 'gxiagxila', { remap = true, desc = 'Swap arg left' })
  vim.keymap.set('n', ')', 'gxiagxina', { remap = true, desc = 'Swap arg right' })
end)

later(function() require('mini.pairs').setup({ modes = { command = true } }) end)

-- For the terminal tab and grug-far path pickers. The rest use Snacks, which also
-- takes back `vim.ui.select()` in '40_plugins.lua'.
later(function()
  require('mini.pick').setup({
    mappings = {
      -- The marked items, or every match when none is marked.
      send_to_qflist = {
        char = '<C-q>',
        func = function()
          local matches = MiniPick.get_picker_matches()
          if not matches then return end
          local items = (matches.marked and #matches.marked > 0) and matches.marked or matches.all
          if not items or #items == 0 then return end
          MiniPick.default_choose_marked(items, { list_type = 'quickfix' })
          return true
        end,
      },
    },
  })
end)

later(function()
  -- File names that 'friendly-snippets' uses for these languages.
  local latex_patterns = { 'latex/**/*.json', '**/latex.json' }
  local lang_patterns = {
    tex = latex_patterns,
    plaintex = latex_patterns,
    markdown_inline = { 'markdown.json' },
  }

  -- `$TM_FILENAME_BASE_PASCAL` and `$TM_FILENAME_BASE_CAMEL` in our snippets:
  -- `UserProfileCard` and `userProfileCard` in 'user-profile-card.tsx'.
  local to_pascal_case = function(name)
    local parts = vim.split(name, '[-_ ]+', { trimempty = true })
    if #parts == 0 then return name end
    for i, part in ipairs(parts) do
      parts[i] = part:sub(1, 1):upper() .. part:sub(2)
    end
    return table.concat(parts)
  end
  local insert_with_lookup = function(snippet)
    local pascal = to_pascal_case(vim.fn.expand('%:t:r'))
    local lookup =
      { TM_FILENAME_BASE_PASCAL = pascal, TM_FILENAME_BASE_CAMEL = pascal:sub(1, 1):lower() .. pascal:sub(2) }
    return MiniSnippets.default_insert(snippet, { lookup = lookup })
  end

  local snippets = require('mini.snippets')
  snippets.setup({
    snippets = {
      snippets.gen_loader.from_file(vim.fn.stdpath('config') .. '/snippets/global.json'),
      snippets.gen_loader.from_lang({ lang_patterns = lang_patterns }),
    },
    expand = { insert = insert_with_lookup },
  })
end)

-- `sh` moves the buffer to the left split ('20_keymaps.lua').
later(function() require('mini.surround').setup({ mappings = { highlight = '' } }) end)
