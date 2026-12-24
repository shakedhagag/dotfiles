-- Aligned by hand.
-- stylua: ignore start

-- General ====================================================================
vim.g.mapleader = ' '

-- No remote plugins here, so skip looking up their language hosts.
vim.g.loaded_node_provider    = 0
vim.g.loaded_perl_provider    = 0
vim.g.loaded_python3_provider = 0
vim.g.loaded_ruby_provider    = 0

vim.o.mouse        = 'a'
vim.o.smoothscroll = true
vim.o.switchbuf    = 'usetab'
vim.o.undofile     = true
vim.o.clipboard    = 'unnamedplus'
vim.o.shada        = "'100,<50,s10,:1000,/100,@100,h" -- Kept small for startup

-- UI =========================================================================
vim.o.breakindent    = true
vim.o.breakindentopt = 'list:-1' -- Align wrapped list items with their text
vim.o.cmdheight      = 0
vim.o.colorcolumn    = '+1'
vim.o.cursorline     = true
vim.o.cursorlineopt  = 'screenline,number'
vim.o.linebreak      = true
vim.o.list           = true
vim.o.laststatus     = 3
vim.o.number         = true
vim.o.relativenumber = true
vim.o.pumborder      = 'rounded'
vim.o.pumheight      = 10
vim.o.pummaxwidth    = 100
vim.o.ruler          = false
vim.o.shortmess      = 'CFOSWaco'
vim.o.showmode       = false
vim.o.signcolumn     = 'yes'
vim.o.splitbelow     = true
vim.o.splitkeep      = 'screen'
vim.o.splitright     = true
vim.o.winborder      = 'rounded'
vim.o.wrap           = false

-- Experimental native messages and cmdline UI.
require('vim._core.ui2').enable()

vim.o.fillchars = 'eob: ,fold:╌,foldopen:,foldclose:,diff:╱'

-- Diff mode closer to delta: histogram algorithm, word-level emphasis.
vim.opt.diffopt:remove({ 'inline:char', 'linematch:40' })
vim.opt.diffopt:append({ 'algorithm:histogram', 'inline:word', 'linematch:60' })
vim.opt.jumpoptions:append('view')
vim.o.listchars = 'extends:…,nbsp:␣,precedes:…,tab:> '

-- 'plugin/40_plugins.lua' switches to indent folds where tree-sitter has none.
vim.o.foldlevel      = 99
vim.o.foldlevelstart = 99
vim.o.foldmethod     = 'expr'
vim.o.foldexpr       = 'v:lua.vim.treesitter.foldexpr()'
vim.o.foldnestmax    = 10
vim.o.foldtext       = ''

-- A chevron only on the line that opens a fold; the native fold column marks
-- every line inside one.
Config.fold_chevron = function()
  local lnum = vim.v.lnum
  local level = vim.fn.foldlevel(lnum)
  if level == 0 then return ' ' end
  if lnum > 1 and level <= vim.fn.foldlevel(lnum - 1) then return ' ' end
  return vim.fn.foldclosed(lnum) == -1 and '' or ''
end

Config.fold_chevron_click = function(_, _, button, _)
  if button ~= 'l' then return end
  local mouse = vim.fn.getmousepos()
  if mouse.winid == 0 or mouse.line == 0 then return end
  vim.api.nvim_win_call(mouse.winid, function()
    vim.api.nvim_win_set_cursor(mouse.winid, { mouse.line, 0 })
    vim.cmd('normal! za')
  end)
end

-- `%l` comes before `%#LineNr#` so the cursor line keeps `CursorLineNr`.
vim.o.statuscolumn = '%s%=%l %#LineNr#%@v:lua.Config.fold_chevron_click@%{v:lua.Config.fold_chevron()}%T '

-- Closed folds as dim as the chevrons. Every `:colorscheme` resets the link.
local mute_folded = function() vim.api.nvim_set_hl(0, 'Folded', { link = 'LineNr' }) end
Config.new_autocmd('ColorScheme', nil, mute_folded, 'Mute closed folds')
mute_folded()

-- Editing ====================================================================
vim.o.expandtab     = true
vim.o.formatoptions = 'rqnl1j'
vim.o.ignorecase    = true
vim.o.infercase     = true
vim.o.shiftwidth    = 2
vim.o.smartcase     = true
vim.o.smartindent   = true
vim.o.spelloptions  = 'camel'
vim.o.tabstop       = 2
vim.o.virtualedit   = 'block'

vim.o.iskeyword = '@,48-57,_,192-255,-' -- Dash is part of a word

-- List item: digits, `-`, `+` or `*`, then optional `.` or `)`, then a space.
vim.o.formatlistpat = [[^\s*[0-9\-\+\*]\+[\.\)]*\s\+]]

vim.o.complete        = '.,w,b,kspell'
vim.o.completeopt     = 'menuone,noselect,fuzzy,nosort'
vim.o.completetimeout = 100

-- Autocommands ===============================================================

-- On `FileType`, because filetype plugins add these flags back.
local fix_formatoptions = function() vim.cmd('setlocal formatoptions-=c formatoptions-=o') end
Config.new_autocmd('FileType', nil, fix_formatoptions, "Proper 'formatoptions'")

vim.lsp.document_color.enable(false)

-- A save before conform's deferred setup is a no-op, not an error.
local format_on_save = function(args)
  if not Config.conform_ready then return end
  require('conform').format({ bufnr = args.buf })
end
Config.new_autocmd('BufWritePre', '*', format_on_save, 'Format on save')

-- VS Code: `files.autoSave: onFocusChange`. `nested` so the write still runs
-- format on save.
vim.api.nvim_create_autocmd('FocusLost', {
  group = vim.api.nvim_create_augroup('config-autosave', {}),
  nested = true,
  desc = 'Autosave on focus loss',
  callback = function()
    if vim.bo.buftype ~= '' or vim.bo.readonly or not vim.bo.modifiable then return end
    if vim.fn.filereadable(vim.fn.expand('%:p')) == 0 then return end
    vim.cmd('silent! lockmarks update')
  end,
})

-- Diagnostics ================================================================
-- Deferred so startup does not load `vim.diagnostic`.
Config.later(function()
  vim.diagnostic.config({
    signs = { priority = 9999, severity = { min = 'WARN' } },
    virtual_text = { current_line = true, severity = 'ERROR' },
  })
end)

-- stylua: ignore end

-- PowerShell instead of cmd.exe, with the flags from `:h shell-powershell`.
-- `-NoProfile` keeps `:!cmd` fast; the terminal dock starts the shell without
-- flags, so it does load the profile.
if vim.fn.has('win32') == 1 then
  vim.o.shell = vim.fn.executable('pwsh') == 1 and 'pwsh' or 'powershell'
  vim.o.shellcmdflag = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -Command '
    .. '[Console]::InputEncoding=[Console]::OutputEncoding=[System.Text.UTF8Encoding]::new();'
    .. "$PSDefaultParameterValues['Out-File:Encoding']='utf8';"
    .. 'Remove-Alias -Force -ErrorAction SilentlyContinue tee;'
  vim.o.shellredir = '2>&1 | %%{ "$_" } | Out-File %s; exit $LastExitCode'
  vim.o.shellpipe = '2>&1 | %%{ "$_" } | tee %s; exit $LastExitCode'
  vim.o.shellquote = ''
  vim.o.shellxquote = ''
end
