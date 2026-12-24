-- State and helpers shared between config files. 'plugin/' files are sourced
-- alphabetically, so read a field owned by a later file (`Config.Pickers`,
-- `Config.Terminal`, ...) only inside function bodies, never at source time.
_G.Config = {}

-- Captured before `MiniMisc.setup_auto_root()` starts changing the cwd.
Config.launch_dir = vim.fn.getcwd()

-- Oil ('plugin/24_explorer.lua') owns directory browsing: load neither netrw
-- nor its Nvim 0.13 replacement 'dir'. Set before runtime plugins load.
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.g.loaded_nvim_dir_plugin = true

local gr = vim.api.nvim_create_augroup('custom-config', {})
Config.new_autocmd = function(event, pattern, callback, desc)
  local opts = { group = gr, pattern = pattern, callback = callback, desc = desc }
  vim.api.nvim_create_autocmd(event, opts)
end

-- The selected lines. Leaves Visual mode, which is what sets the marks.
Config.visual_selection = function()
  vim.cmd('normal! \27')
  return vim.fn.getregion(vim.fn.getpos("'<"), vim.fn.getpos("'>"), { type = vim.fn.visualmode() })
end

-- "Frame root" and "frontend" are defined in CONTEXT.md. Both take a path
-- (default: cwd) and return nil outside a frame repo.
Config.frame_root = function(path)
  local home = vim.env.HOME or vim.fn.expand('~')
  return vim.fs.root(
    path or vim.fn.getcwd(),
    function(_, dir) return #dir >= #home and vim.fn.isdirectory(dir .. '/frontend/apps/web') == 1 end
  )
end

Config.frontend = function(path)
  local root = Config.frame_root(path)
  return root and (root .. '/frontend') or nil
end

-- Loaded here because the scheduling helpers below use 'mini.misc'.
vim.pack.add({ 'https://github.com/nvim-mini/mini.nvim' })

-- `now()` is for what the first screen needs. `later()` callbacks run after it,
-- in registration order; `later_pending` counts the queued ones, so tests can
-- wait for startup to finish. `now_if_args()` is `now()` for `nvim <file>`.
local misc = require('mini.misc')
Config.now = function(f) misc.safely('now', f) end
Config.later_pending = 0
Config.later = function(f)
  Config.later_pending = Config.later_pending + 1
  misc.safely('later', function()
    local ok, err = pcall(f)
    Config.later_pending = Config.later_pending - 1
    if not ok then error(err, 0) end
  end)
end
Config.now_if_args = vim.fn.argc(-1) > 0 and Config.now or Config.later

-- Preload while this Neovim's runtime directory still exists: after a
-- background `brew upgrade neovim`, a plugin calling `vim.deprecate` would
-- otherwise fail to load it.
pcall(require, 'vim.deprecated.health')
