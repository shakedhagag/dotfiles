-- Run: nvim --headless -u NONE -l scripts/test-terminal-palettes.lua
-- The Windows terminals and Ghostty's titlebar carry the generated Ghostty palette.
local root = 'home/dot_config/'
local read = function(path) return table.concat(vim.fn.readfile(path), '\n') end
local ghostty = '\n' .. read(root .. 'ghostty/themes/solarized-osaka-vivid')
local ansi = {}
for n, color in ghostty:gmatch('\npalette = (%d+)=(#%x+)') do
  ansi[tonumber(n) + 1] = color
end
assert(#ansi == 16, 'Expected 16 ANSI colors in the Ghostty theme')
local background, foreground = ghostty:match('\nbackground = (#%x+)'), ghostty:match('\nforeground = (#%x+)')

local fragment = 'home/AppData/Local/Microsoft/Windows Terminal/Fragments/dotfiles/solarized-osaka.json.tmpl'
local scheme = vim.json.decode(read(fragment)).schemes[1]
for i, name in ipairs({ 'black', 'red', 'green', 'yellow', 'blue', 'purple', 'cyan', 'white' }) do
  assert(scheme[name] == ansi[i], 'Windows Terminal ' .. name .. ' differs from Ghostty')
  local bright = 'bright' .. name:sub(1, 1):upper() .. name:sub(2)
  assert(scheme[bright] == ansi[i + 8], 'Windows Terminal ' .. bright .. ' differs from Ghostty')
end
assert(scheme.background == background and scheme.foreground == foreground, 'Windows Terminal base colors differ')

local wezterm = dofile(root .. 'wezterm/colors.lua')
assert(vim.deep_equal(wezterm.ansi, vim.list_slice(ansi, 1, 8)), 'WezTerm ansi differs from Ghostty')
assert(vim.deep_equal(wezterm.brights, vim.list_slice(ansi, 9, 16)), 'WezTerm brights differ from Ghostty')
assert(wezterm.background == background and wezterm.foreground == foreground, 'WezTerm base colors differ')
assert(wezterm.tab_bar.background == background, 'WezTerm tab bar differs from the background')

local titlebar = read(root .. 'ghostty/config'):match('\nwindow%-titlebar%-background = (%x+)')
assert('#' .. titlebar == background, 'Ghostty titlebar differs from the theme background')
print('Terminal palettes: WezTerm, Windows Terminal and the Ghostty titlebar match Ghostty OK')
