-- Frame's Tailwind v4 entry point, from the checkout the server runs in.
local globals_css = function(root)
  local frontend = Config.frontend(vim.fs.dirname(root)) or Config.frontend() or (vim.env.HOME .. '/frame/frontend')
  return frontend .. '/packages/ui/src/styles/globals.css'
end

return {
  settings = {
    tailwindCSS = { classFunctions = { 'cn', 'cva', 'clsx', 'twMerge' } },
  },
  -- Replaces the stock `before_init`, so it has to set `tabSize` too.
  before_init = function(params, config)
    config.settings = vim.tbl_deep_extend('keep', config.settings, {
      editor = { tabSize = vim.lsp.util.get_effective_tabstop() },
      tailwindCSS = { experimental = { configFile = globals_css(vim.uri.to_fname(params.rootUri)) } },
    })
  end,
}
