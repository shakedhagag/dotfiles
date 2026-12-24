local config_files = { '.oxlintrc.json', '.oxlintrc.jsonc', 'oxlint.config.ts', 'oxlint.config.mts' }

---@type vim.lsp.Config
return {
  -- Prefer the monorepo root over a nested config: one server then covers the
  -- workspace and finds the hoisted 'node_modules/.bin/oxlint' and JS plugins.
  root_dir = function(bufnr, on_dir)
    if not vim.fs.root(bufnr, config_files) then return end
    on_dir(vim.fs.root(bufnr, vim.list_extend({ 'pnpm-workspace.yaml', '.git' }, config_files)))
  end,
  -- `tsc --lsp` type-checks already. A second pass here takes 1.5-1.8s per edit
  -- and blocks `vim.lsp.buf.code_action()`, which waits for every server.
  settings = { typeAware = false },
}
