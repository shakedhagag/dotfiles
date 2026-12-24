-- Fails on overwritten keymaps and on an incomplete startup. 'smoke.sh' loads it
-- before the config, to watch `vim.keymap.set`, and calls `SmokeVerify()` after.

local function norm_lhs(lhs)
  local l = lhs:gsub('^ ', '<Space>'):gsub('^<[Ll]eader>', '<Space>')
  return vim.fn.keytrans(vim.keycode(l))
end

local mode_groups = { [''] = { 'n', 'x', 's', 'o' }, v = { 'x', 's' }, ['!'] = { 'i', 'c' } }

--- Call `fn` with 'mode lhs' for each mode a global mapping covers.
local function each_global_map(modes, lhs, opts, fn)
  if opts and (opts.buffer or opts.buf) then return end
  for _, mode in ipairs(type(modes) == 'table' and modes or { modes }) do
    for _, m in ipairs(mode_groups[mode] or { mode }) do
      fn(m .. ' ' .. norm_lhs(lhs))
    end
  end
end

-- The outermost frame in the file that calls `vim.keymap.set`, so a helper such
-- as `nmap_leader` reports where it was used.
local function caller_site()
  local site = debug.getinfo(3, 'Sl')
  for level = 4, math.huge do
    local info = debug.getinfo(level, 'Sl')
    if not info or info.short_src ~= site.short_src then break end
    site = info
  end
  return site.short_src .. ':' .. site.currentline
end

local active, overwrites = {}, {}
local orig_set, orig_del = vim.keymap.set, vim.keymap.del

---@diagnostic disable-next-line: duplicate-set-field
vim.keymap.set = function(modes, lhs, rhs, opts)
  local site = caller_site()
  each_global_map(modes, lhs, opts, function(key)
    if active[key] then
      overwrites[key] = overwrites[key] or { active[key] }
      table.insert(overwrites[key], site)
    end
    active[key] = site
  end)
  return orig_set(modes, lhs, rhs, opts)
end

---@diagnostic disable-next-line: duplicate-set-field
vim.keymap.del = function(modes, lhs, opts)
  each_global_map(modes, lhs, opts, function(key) active[key] = nil end)
  return orig_del(modes, lhs, opts)
end

-- What the hook cannot see. Only 'v' can list two mappings for one lhs: its
-- Visual and Select halves.
local function split_visual_maps()
  local sources = {}
  for _, m in ipairs(vim.api.nvim_get_keymap('v')) do
    local lhs = norm_lhs(m.lhs)
    if vim.startswith(lhs, '<Space>') then
      local info = m.callback and debug.getinfo(m.callback, 'S')
      local source = info and (info.short_src .. ':' .. info.linedefined) or ('rhs:' .. (m.rhs or ''))
      sources[lhs] = sources[lhs] or {}
      sources[lhs][source] = true
    end
  end
  return vim.tbl_filter(function(lhs) return vim.tbl_count(sources[lhs]) > 1 end, vim.tbl_keys(sources))
end

--- `<Leader>` groups without a clue in 'mini.clue': a letter with a mapping
--- behind it, or two letters with several.
local function groups_without_clue()
  local clues = {}
  for _, c in ipairs(Config.leader_group_clues or {}) do
    clues[c.mode .. ' ' .. norm_lhs(c.keys)] = true
  end
  local missing = {}
  for _, mode in ipairs({ 'n', 'x' }) do
    local mapped, behind = {}, {}
    for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
      local lhs = norm_lhs(m.lhs)
      mapped[lhs] = true
      for _, letters in ipairs({ '%a', '%a%a' }) do
        local group, rest = lhs:match('^(<Space>' .. letters .. ')(.+)$')
        if group and rest:find('%w') then behind[group] = (behind[group] or 0) + 1 end
      end
    end
    for group, count in pairs(behind) do
      local nested = #group > #'<Space>a'
      if not clues[mode .. ' ' .. group] and not mapped[group] and (count > 1 or not nested) then
        table.insert(missing, mode .. ' ' .. group)
      end
    end
  end
  return missing
end

function SmokeVerify()
  local failed = false
  local report = function(message)
    failed = true
    print(message)
  end
  local check = function(cond, message)
    if not cond then report('FAIL ' .. message) end
  end

  if Config == nil then return report('FAIL the config did not load') end
  local drained = vim.wait(5000, function() return Config.later_pending == 0 end, 5)
  check(drained, 'Config.later() queue did not drain (pending=' .. tostring(Config.later_pending) .. ')')

  for key, sites in vim.spairs(overwrites) do
    report('DUPLICATE ' .. key .. ' <- ' .. table.concat(sites, ' -> '))
  end
  for _, lhs in ipairs(split_visual_maps()) do
    report('DUPLICATE v ' .. lhs)
  end
  for _, group in ipairs(groups_without_clue()) do
    report('FAIL Missing Config.leader_group_clues entry for ' .. group)
  end

  check(Config.conform_ready == true, 'Config.conform_ready is not true after startup drain')
  check(Config.Explorer and type(Config.Explorer.open_cwd) == 'function', 'Config.Explorer is not ready')
  check(Config.Agent and Config.Agent.active_adapter() ~= nil, 'Config.Agent active_adapter() is nil')

  vim.cmd('edit /tmp/smoke_test.mdx')
  check(vim.bo.filetype == 'mdx', 'Expected /tmp/smoke_test.mdx filetype=mdx, got ' .. vim.bo.filetype)
  check(vim.treesitter.language.get_lang('mdx') == 'markdown', 'Expected the mdx tree-sitter language to be markdown')
  check(vim.wo.foldmethod == 'expr', 'Expected mdx foldmethod=expr, got ' .. vim.wo.foldmethod)

  if not failed then print('keymaps: no duplicates') end
end
