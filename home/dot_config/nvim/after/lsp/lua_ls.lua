return {
  on_attach = function(client)
    -- The server's own list is too long for 'mini.completion'.
    client.server_capabilities.completionProvider.triggerCharacters = { '.', ':', '#', '(' }
  end,
  settings = {
    Lua = {
      runtime = { version = 'LuaJIT', path = vim.split(package.path, ';') },
      workspace = {
        ignoreSubmodules = true,
        library = { vim.env.VIMRUNTIME },
      },
      diagnostics = {
        -- Set at runtime by 'init.lua', 'mini.nvim' and 'snacks.nvim'.
        globals = {
          'Config',
          'MiniBufremove',
          'MiniCompletion',
          'MiniDiff',
          'MiniExtra',
          'MiniGit',
          'MiniIcons',
          'MiniJump2d',
          'MiniKeymap',
          'MiniMisc',
          'MiniNotify',
          'MiniPick',
          'MiniSessions',
          'MiniSnippets',
          'MiniStatusline',
          'MiniTrailspace',
          'MiniVisits',
          'Snacks',
        },
      },
    },
  },
}
