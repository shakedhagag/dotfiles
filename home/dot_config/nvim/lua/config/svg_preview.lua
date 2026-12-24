-- Floats cannot show the SVG icons that `@frame/ui-assets` and `lucide-react`
-- embed in their JSDoc as `![alt](data:image/svg+xml;base64,...)`. Draws them in
-- Braille characters instead.
local M = {}

local IMAGE = '^(.-)!%[(.-)%]%(data:image/svg%+xml;base64,([A-Za-z0-9+/=]+)%s*%)(.*)$'
local WIDTH, HEIGHT = 24, 24
-- The documentation comes from a language server: leave an oversized image as
-- Markdown rather than stall completion.
local MAX_BASE64, TIMEOUT_MS = 65536, 250
-- A Braille cell is 2x4 pixels: `DOTS[x][y]` is the bit of each.
local DOTS = { { 1, 2, 4, 64 }, { 8, 16, 32, 128 } }

---@param b64 string
---@return string? pixels One grayscale byte each
local rasterize = function(b64)
  if vim.fn.executable('magick') ~= 1 then return end
  local ok, svg = pcall(vim.base64.decode, b64)
  if not ok or svg == '' then return end

  local size = ('%dx%d!'):format(WIDTH, HEIGHT)
  local cmd = { 'magick', '-background', 'white', 'svg:-', '-flatten', '-resize', size, '-depth', '8', 'gray:-' }
  local res = vim.system(cmd, { stdin = svg }):wait(TIMEOUT_MS)
  if res.code == 0 and #res.stdout >= WIDTH * HEIGHT then return res.stdout end
end

---@param pixels string
---@return string[]
local to_braille = function(pixels)
  local is_dark = function(x, y) return pixels:byte(y * WIDTH + x + 1) < 180 end
  local lines = { '' }
  for y = 0, HEIGHT - 1, 4 do
    local cells = {}
    for x = 0, WIDTH - 1, 2 do
      local bits = 0
      for dx = 0, 1 do
        for dy = 0, 3 do
          if is_dark(x + dx, y + dy) then bits = bits + DOTS[dx + 1][dy + 1] end
        end
      end
      table.insert(cells, bits == 0 and ' ' or vim.fn.nr2char(0x2800 + bits))
    end
    local line = table.concat(cells):gsub('%s+$', '')
    if line ~= '' then table.insert(lines, '  ' .. line) end
  end
  table.insert(lines, '')
  return lines
end

local cache = {} ---@type table<string, string[]|false>
local render = function(b64)
  if #b64 > MAX_BASE64 then return false end
  if cache[b64] == nil then
    local pixels = rasterize(b64)
    cache[b64] = pixels and to_braille(pixels) or false
  end
  return cache[b64]
end

--- Markdown `lines` with each embedded SVG drawn; one that cannot be stays as
--- it is.
---@param lines string[]
---@return string[]
M.expand = function(lines)
  local out = {}
  for _, line in ipairs(lines) do
    local before, alt, b64, after = line:match(IMAGE)
    local art = b64 and render(b64)
    if art then
      local label = vim.trim(before .. ' ' .. alt)
      if label ~= '' then table.insert(out, label) end
      vim.list_extend(out, art)
      if after ~= '' then table.insert(out, after) end
    else
      table.insert(out, line)
    end
  end
  return out
end

return M
