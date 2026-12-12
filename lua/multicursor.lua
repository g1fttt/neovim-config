-- https://gist.github.com/JakovFreund/2216528e89ab2dbdfc1e786ea0a3b3d1

local M = {}

local namespace = vim.api.nvim_create_namespace("nvim.multicursor")

-- move the primary cursor onto an extra cursor's position, removing that extra cursor
local function take_primary(row, col)
  vim.api.nvim_win_set_cursor(0, { row, col })

  local start = { row - 1, col }
  local end_ = { row - 1, col }

  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, namespace, start, end_, {})) do
    vim.api.nvim_buf_del_extmark(0, namespace, m[1])
  end
end

-- normal s: add a cursor at the current word, jump to its next whole-word match.
function M.next_word()
  local word = vim.fn.expand("<cword>")
  if word == "" then
    return
  end

  vim.bo.follow = false

  local pos = vim.fn.searchpos([[\<]], "bcn", vim.fn.line("."))

  vim.api.nvim_buf_set_extmark(0, namespace, pos[1] - 1, pos[2] - 1, {})
  vim.fn.setreg("/", [[\V\C\<]] .. vim.fn.escape(word, [[\]]) .. [[\>]])
  vim.v.searchforward = 1
  vim.cmd("normal! n")

  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  take_primary(row, col)
  vim.bo.follow = true
end

-- set the search pattern to the exact selected text. Returns selection start, end, pattern.
local function select_pattern()
  local start, end_ = vim.fn.getpos('v'), vim.fn.getpos('.')
  if start[2] > end_[2] or (start[2] == end_[2] and start[3] > end_[3]) then
    start, end_ = end_, start
  end

  local text = vim.fn.getregion(start, end_, { type = vim.fn.mode() })
  local escaped = vim.tbl_map(function(l)
    return vim.fn.escape(l, [[\]])
  end, text)

  vim.fn.setreg('/', [[\V\C]] .. table.concat(escaped, [[\n]]))
  vim.bo.follow = false

  return start, end_, vim.fn.getreg('/')
end

-- add a cursor for the selection and select the next match.
-- cursors are placed with the native `zq` operator (not the extmark API), because only
-- `zq` gives each cursor its own selection. Placing cursors through the API can't do that
-- yet (neovim/neovim#42258).
function M.next_selection()
  local start, end_, pat = select_pattern()
  vim.api.nvim_win_set_cursor(0, { end_[2], end_[3] - 1 })

  local m = vim.fn.searchpos(pat, 'W')
  if m[1] == 0 then -- no further match: keep the selection as it was
    vim.cmd('normal! \27gv')
    vim.bo.follow = true
    return
  end

  local me = vim.fn.searchpos(pat, 'cenW')
  -- run zq over the range from the first selection to the end of the new match
  vim.cmd('normal! \27')
  vim.api.nvim_buf_set_mark(0, '<', start[2], start[3] - 1, {})
  vim.api.nvim_buf_set_mark(0, '>', me[1], me[2] - 1, {})
  vim.cmd('normal! gvzqgn')
  take_primary(m[1], m[2] - 1)
  vim.cmd('normal! gn\27') -- the primary's own `gv` area is the new match
  vim.bo.follow = true

  -- sent as if typed, so it repeats at every cursor and each one reselects its match.
  vim.api.nvim_feedkeys('gv', 'n', false)
end

function M.all_selection()
  local s = select_pattern()
  vim.cmd('normal! \27')

  local view = vim.fn.winsaveview()
  vim.cmd('normal! ggVGzqgn')
  vim.fn.winrestview(view)
  take_primary(s[2], s[3] - 1)
  vim.cmd('normal! gn\27')                -- the primary's own `gv` area is its match
  vim.bo.follow = true
  vim.api.nvim_feedkeys('gv', 'n', false) -- as if typed: selects the match at every cursor
end

return M
