-- `--lsp` needs TypeScript 7.0+, and older versions fail without an error.
---@param bin string
---@return boolean
local supports_lsp = function(bin)
  if vim.fn.executable(bin) ~= 1 then return false end
  local out = vim.system({ bin, '--version' }, { text = true }):wait()
  local version = vim.version.parse(out.stdout)
  return out.code == 0 and version ~= nil and version.major >= 7
end

local bin_cache = {} ---@type table<string, string>

--- The TypeScript 7+ binary for `root`: the project's own, Mason's, then `$PATH`.
---@param root string
---@return string?
local resolve_tsc = function(root)
  if bin_cache[root] then return bin_cache[root] end
  local candidates = {
    vim.fs.joinpath(root, 'node_modules', '.bin', 'tsc'),
    -- By path, as `$PATH` lacks it until `mason.setup()` runs.
    vim.fs.joinpath(vim.fn.stdpath('data'), 'mason', 'bin', 'tsc'),
    'tsc',
  }
  bin_cache[root] = vim.iter(candidates):find(supports_lsp)
  return bin_cache[root]
end

---@type vim.lsp.Config
return {
  -- The stock `cmd` runs the binary its own `root_dir` found, so overriding
  -- `root_dir` means overriding `cmd` too.
  cmd = function(dispatchers, config)
    local bin = resolve_tsc(config.root_dir)
    if bin == nil then
      error('tsc: no binary supporting `--lsp` found (requires TypeScript 7.0+). Install it with `:Mason` -> tsc.')
    end
    return vim.lsp.rpc.start({ bin, '--lsp', '--stdio' }, dispatchers)
  end,

  -- Prefer the monorepo root over the nearest lockfile: one server then covers
  -- the workspace.
  root_dir = function(bufnr, on_dir)
    local markers = { 'pnpm-workspace.yaml', 'turbo.json', 'nx.json', '.git', 'package.json' }
    on_dir(vim.fs.root(bufnr, markers) or vim.fn.getcwd())
  end,

  settings = {
    ['js/ts'] = {
      -- Auto-imports for monorepos with subpath exports, like
      -- `@frame/ui/components/button`.
      preferences = {
        importModuleSpecifier = 'non-relative',
        importModuleSpecifierEnding = 'minimal',
        includePackageJsonAutoImports = 'on',
        preferTypeOnlyAutoImports = true,
        jsxAttributeCompletionStyle = 'auto',
        -- Not a bare `**/dist/**`, which also matches 'node_modules/<pkg>/dist',
        -- where packages such as `effect` keep their types. Patterns relative to
        -- the root (`dist/**`) do not match in this server.
        autoImportFileExcludePatterns = {
          '**/.next/**',
          '**/apps/*/dist/**',
          '**/packages/*/dist/**',
          '**/.turbo/**',
        },
      },
      suggest = {
        autoImports = true,
        includeCompletionsForImportStatements = true,
      },
    },
  },
}
