-- Run: nvim --headless -n -i NONE -c "lua dofile('scripts/test-snippets.lua')"
-- File-name variables in the TSX snippets. A child takes typed keys, because a
-- snippet only expands in Insert mode.
local child = vim.fn.jobstart({ vim.v.progpath, '--embed', '--headless', '-n', '-i', 'NONE' }, { rpc = true })
local exec = function(code, ...) return vim.rpcrequest(child, 'nvim_exec_lua', code, { ... }) end
local ok, err = xpcall(function()
  exec([[
    assert(vim.wait(5000, function() return Config.later_pending == 0 end), 'Deferred config did not finish')
    vim.cmd('enew')
    vim.api.nvim_buf_set_name(0, vim.fn.tempname() .. '/user-profile-card.tsx')
    vim.bo.filetype = 'typescriptreact'
  ]])
  for _, case in ipairs({
    { 'rfc', 'export const UserProfileCard = (props : {}) => {' },
    { 'rfce', 'export function UserProfileCard() {' },
    { 'crhn', 'export const userProfileCard = () => {' },
    { 'us', 'const [state, setState] = useState(initValue)' },
  }) do
    vim.rpcrequest(child, 'nvim_input', 'cc' .. case[1] .. '<C-j>')
    local line = function() return exec('return vim.api.nvim_buf_get_lines(0, 0, 1, false)[1]') end
    assert(vim.wait(2000, function() return #line() > #case[1] end), case[1] .. ' did not expand')
    assert(line() == case[2], ('%s expanded to %s'):format(case[1], line()))
    exec("MiniSnippets.session.stop(); vim.cmd('stopinsert'); vim.api.nvim_buf_set_lines(0, 0, -1, false, {})")
    assert(vim.wait(2000, function() return exec("return vim.api.nvim_get_mode().mode == 'n'") end))
  end
  print('TSX snippets build identifiers from the file name: OK')
end, debug.traceback)

pcall(vim.fn.jobstop, child)
if not ok then
  io.stderr:write(err .. '\n')
  vim.cmd('cquit 1')
end
print('SNIPPETS OK')
vim.cmd('qa!')
