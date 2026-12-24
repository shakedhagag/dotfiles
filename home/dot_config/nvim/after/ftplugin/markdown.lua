-- LSP hover floats are markdown too.
if vim.bo.buftype ~= '' then return end

vim.cmd('setlocal spell wrap')

-- Keep `gO` from 'mini.basics'. The runtime ftplugin sets its own `gO` only where
-- tree-sitter starts.
pcall(vim.keymap.del, 'n', 'gO', { buf = 0 })

vim.b.minisurround_config = {
  custom_surroundings = {
    -- Link: `saiwL` adds, `sdL` deletes, `srLL` replaces.
    L = {
      input = { '%[().-()%]%(.-%)' },
      output = function()
        local link = require('mini.surround').user_input('Link: ')
        return { left = '[', right = '](' .. link .. ')' }
      end,
    },
  },
}
