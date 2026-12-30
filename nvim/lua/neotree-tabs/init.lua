-- neo-tree source "tabs": tab pages with their windows, and below them
-- all listed buffers. Enable it by listing 'neotree-tabs' in neo-tree's
-- `sources`, then :Neotree tabs (or < / > when it is in
-- source_selector.sources).
--   <cr>  go to the tab / window; a buffer: go to the window showing it
--         in this tab, else open it in the last used window
--   d     close the tab / window; delete the buffer (windows stay open)

local renderer = require('neo-tree.ui.renderer')
local manager = require('neo-tree.sources.manager')
local common = require('neo-tree.sources.common.components')

local M = {
  name = 'tabs',
  display_name = ' 󰓩 Tabs & Buffers ',
}

local api = vim.api

-- windows worth listing: not floating, not neo-tree itself
local function listed(win)
  if api.nvim_win_get_config(win).relative ~= '' then return false end
  return vim.bo[api.nvim_win_get_buf(win)].filetype ~= 'neo-tree'
end

-- the window the user was in on a tab: from inside neo-tree on the
-- current tab that is the previous window, not neo-tree's own
local function active_win(tab)
  local win = api.nvim_tabpage_get_win(tab)
  if tab == api.nvim_get_current_tabpage() and not listed(win) then
    local prev = vim.fn.win_getid(vim.fn.winnr('#'))
    if prev ~= 0 then win = prev end
  end
  return win
end

-- display fields shared by window and buffer rows
local function buf_fields(buf)
  local bufname = api.nvim_buf_get_name(buf)
  local name
  if vim.bo[buf].buftype == 'terminal' then
    name = 'term: ' .. (bufname:match('term://.-//%d+:(.*)$') or bufname)
  elseif bufname == '' then
    name = '[No Name]'
  else
    name = vim.fn.fnamemodify(bufname, ':t')
  end
  return {
    name = name,
    path = bufname ~= '' and bufname or nil,
    ext = name:match('%.([^.]+)$'),
    modified = vim.bo[buf].modified,
    -- directory of the file, to tell same-named files apart
    dir = bufname ~= '' and vim.bo[buf].buftype == ''
      and vim.fn.fnamemodify(bufname, ':~:.:h') or nil,
  }
end

local function item(id, buf, extra)
  local f = buf_fields(buf)
  extra.buf, extra.modified, extra.dir = buf, f.modified, f.dir
  return {
    id = id, name = f.name, type = 'file', path = f.path, ext = f.ext,
    extra = extra,
  }
end

local function build(state)
  local cur_tab = api.nvim_get_current_tabpage()
  state.tabs_active = {}

  local tabs = {}
  for nr, tab in ipairs(api.nvim_list_tabpages()) do
    state.tabs_active[tab] = active_win(tab)
    local children = {}
    for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
      if listed(win) then
        table.insert(children, item('win:' .. win, api.nvim_win_get_buf(win),
          { kind = 'win', tab = tab, win = win }))
      end
    end
    table.insert(tabs, {
      id = 'tab:' .. tab,
      name = 'Tab ' .. nr,
      type = 'directory',
      loaded = true,
      children = children,
      extra = { kind = 'tab', tab = tab, current = tab == cur_tab },
    })
  end

  local cur_buf = api.nvim_win_get_buf(state.tabs_active[cur_tab])
  state.tabs_cur_buf = cur_buf
  local bufs = {}
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and vim.bo[buf].filetype ~= 'neo-tree' then
      table.insert(bufs, item('buf:' .. buf, buf, { kind = 'buf' }))
    end
  end

  local roots = {
    { id = 'tabs-root', name = 'TABS (' .. #tabs .. ')', type = 'directory',
      loaded = true, children = tabs },
    { id = 'bufs-root', name = 'BUFFERS (' .. #bufs .. ')', type = 'directory',
      loaded = true, children = bufs },
  }
  state.default_expanded_nodes = { 'tabs-root', 'bufs-root' }
  for _, t in ipairs(tabs) do table.insert(state.default_expanded_nodes, t.id) end
  renderer.show_nodes(roots, state)
end

M.navigate = function(state, path, path_to_reveal, callback)
  state.path = path or state.path or vim.fn.getcwd()
  state.dirty = false
  build(state)
  if type(callback) == 'function' then vim.schedule(callback) end
end

-- components ---------------------------------------------------------------

M.components = {
  indent = common.indent,
  icon = function(config, node, state)
    if node:get_depth() == 1 then return { text = '' } end
    if node.type == 'directory' then
      return { text = '󰓩 ', highlight = 'NeoTreeDirectoryIcon' }
    end
    return common.icon(config, node, state)
  end,
  name = function(config, node, state)
    local e = node.extra or {}
    if node:get_depth() == 1 then
      return { text = node.name, highlight = 'NeoTreeRootName' }
    end
    if e.kind == 'tab' then
      return {
        text = node.name .. (e.current and '  (current)' or ''),
        highlight = e.current and 'NeoTreeRootName' or 'NeoTreeDirectoryName',
      }
    end
    local active
    if e.kind == 'win' then
      active = state.tabs_active and state.tabs_active[e.tab] == e.win
    else
      active = state.tabs_cur_buf == e.buf
    end
    return {
      text = node.name .. (e.modified and ' [+]' or '')
        .. (e.dir and e.dir ~= '.' and ('  ' .. e.dir) or ''),
      highlight = active and 'NeoTreeFileNameOpened' or 'NeoTreeFileName',
    }
  end,
}

-- commands -----------------------------------------------------------------

local function refresh() manager.refresh(M.name) end

local function node_extra(state)
  local node = state.tree:get_node()
  return node and node.extra
end

local function open_buf(state, buf)
  if not api.nvim_buf_is_valid(buf) then return end
  local tab = api.nvim_get_current_tabpage()
  for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
    if listed(win) and api.nvim_win_get_buf(win) == buf then
      return api.nvim_set_current_win(win)
    end
  end
  local win = state.tabs_active and state.tabs_active[tab]
  if not (win and api.nvim_win_is_valid(win) and listed(win)) then
    win = vim.iter(api.nvim_tabpage_list_wins(tab)):find(listed)
  end
  if win then
    api.nvim_set_current_win(win)
    api.nvim_win_set_buf(win, buf)
  else
    vim.cmd('vsplit | buffer ' .. buf) -- only neo-tree is open in this tab
  end
end

local function jump(state)
  local e = node_extra(state)
  if not e then return end
  if e.kind == 'buf' then return open_buf(state, e.buf) end
  if not api.nvim_tabpage_is_valid(e.tab) then return end
  api.nvim_set_current_tabpage(e.tab)
  if e.win and api.nvim_win_is_valid(e.win) then
    api.nvim_set_current_win(e.win)
  end
end

local function close(state)
  local e = node_extra(state)
  if not e or not e.kind then return end
  local ok, err = true, nil
  if e.kind == 'buf' then
    if _G.Snacks and Snacks.bufdelete then
      -- keeps windows open; asks before dropping unsaved changes
      ok, err = pcall(Snacks.bufdelete, { buf = e.buf })
    elseif vim.bo[e.buf].modified then
      ok, err = false, 'buffer has unsaved changes'
    else
      ok, err = pcall(vim.cmd, 'bdelete ' .. e.buf)
    end
  elseif e.kind == 'win' then
    ok, err = pcall(api.nvim_win_close, e.win, false)
  elseif #api.nvim_list_tabpages() > 1 then
    ok, err = pcall(vim.cmd, 'tabclose ' .. api.nvim_tabpage_get_number(e.tab))
  else
    ok, err = false, 'the last tab cannot be closed'
  end
  if not ok then
    vim.notify('[tabs] ' .. tostring(err), vim.log.levels.WARN)
  end
  refresh()
end

M.commands = vim.tbl_extend('force',
  require('neo-tree.sources.common.commands'),
  {
    refresh = refresh,
    open = jump,
    tabs_close = close,
  })

-- own renderers: the global ones list file-only columns (git_status,
-- clipboard, ...) that have no meaning here
local row = { { 'indent' }, { 'icon' }, { 'name' } }
M.default_config = {
  renderers = { directory = row, file = row },
  window = { mappings = { d = 'tabs_close' } },
}

-- keep the view current as tabs, windows and buffers come and go
M.setup = function()
  local pending = false
  local group = api.nvim_create_augroup('neotree-tabs', { clear = true })
  api.nvim_create_autocmd(
    { 'TabNew', 'TabClosed', 'TabEnter', 'WinNew', 'WinClosed', 'BufWinEnter',
      'BufModifiedSet', 'BufAdd', 'BufDelete', 'BufFilePost' },
    {
      group = group,
      callback = function()
        if pending then return end
        pending = true
        vim.defer_fn(function()
          pending = false
          pcall(refresh)
        end, 50)
      end,
    })
end

return M
