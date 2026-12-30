-- neo-tree source "cvs_log": `cvs log` of the file in the last used editor
-- window, as a neo-tree view (the cvs-log panel works without neo-tree).
-- Enable it by listing 'cvs-log.neotree' in neo-tree's `sources`, then
-- :Neotree cvs_log (or < / > when it is in source_selector.sources).
--   <cr>  open the revision read-only in the editor window (q there: back)
--   t     open the revision read-only in a new tab
--   d     diff the revision against the working file
--   R     fetch the log again
-- The view follows the file you switch to; logs are cached until R.

local renderer = require('neo-tree.ui.renderer')
local manager = require('neo-tree.sources.manager')
local common = require('neo-tree.sources.common.components')
local cvs_log = require('cvs-log')

local M = {
  name = 'cvs_log',
  display_name = ' Log ',
}

local api = vim.api

local logs = {}     -- filepath -> { revisions = {...} } | { err = msg }
local loading = {}  -- filepath -> true while `cvs log` runs
local last_win = {} -- tab -> last editor window

local function is_editor(win)
  return api.nvim_win_is_valid(win)
    and api.nvim_win_get_config(win).relative == ''
    and vim.bo[api.nvim_win_get_buf(win)].filetype ~= 'neo-tree'
end

-- editor window of the current tab the log is about
local function editor_win()
  local tab = api.nvim_get_current_tabpage()
  local win = last_win[tab]
  if win and is_editor(win) and api.nvim_win_get_tabpage(win) == tab then
    return win
  end
  return vim.iter(api.nvim_tabpage_list_wins(tab)):find(is_editor)
end

-- file the view is about, and the revision shown in its window (if any)
local function target()
  local win = editor_win()
  if not win then return '' end
  return cvs_log.source_file(api.nvim_win_get_buf(win))
end

local function is_cvs_file(path)
  return path ~= '' and vim.fn.isdirectory(vim.fn.fnamemodify(path, ':h') .. '/CVS') == 1
end

local function message(state, text)
  renderer.show_nodes({
    { id = 'log-msg', name = text, type = 'message' },
  }, state)
end

local function build(state)
  local file, viewing = target()
  if not is_cvs_file(file) then
    return message(state, 'CVS LOG: no CVS file in the editor window')
  end
  local fname = vim.fn.fnamemodify(file, ':t')
  -- not committed yet (unknown, or cvs add-ed): no log; don't ask the server
  local wrev = cvs_log.working_revision(file)
  if wrev == nil or wrev == '0' then
    return message(state, 'CVS LOG ' .. fname .. ': <new file>')
  end
  local log = logs[file]
  if not log then
    message(state, 'CVS LOG ' .. fname .. ': loading…')
    if not loading[file] then
      loading[file] = true
      cvs_log.fetch_log(file, function(revisions, err)
        loading[file] = nil
        logs[file] = revisions and { revisions = revisions } or { err = err }
        manager.refresh(M.name)
      end)
    end
    return
  end
  if log.err then
    return message(state, 'CVS LOG ' .. fname .. ' failed: ' .. log.err)
  end

  local working = cvs_log.working_revision(file)
  local revs, expanded = {}, { 'log-root' }
  for _, r in ipairs(log.revisions) do
    local id = 'rev:' .. r.revision
    local comments = {}
    for i, line in ipairs(r.comment) do
      table.insert(comments, {
        id = id .. ':' .. i, name = line, type = 'comment',
        extra = { revision = r.revision },
      })
    end
    table.insert(revs, {
      id = id,
      name = r.revision,
      type = 'revision',
      children = comments,
      extra = {
        revision = r.revision,
        date = r.date:match('^(%S+)') or r.date,
        author = r.author,
        working = r.revision == working,
        viewing = r.revision == viewing,
      },
    })
    table.insert(expanded, id)
  end
  state.cvs_log_file = file
  state.default_expanded_nodes = expanded
  renderer.show_nodes({
    {
      id = 'log-root',
      name = 'CVS LOG ' .. fname .. ' (' .. #revs .. ')',
      type = 'directory',
      loaded = true,
      children = revs,
    },
  }, state)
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
    if node.type == 'revision' then
      return { text = ' ', highlight = 'NeoTreeDirectoryIcon' }
    end
    return { text = '' }
  end,
  name = function(config, node, state)
    local e = node.extra or {}
    if node.type == 'directory' then
      return { text = node.name, highlight = 'NeoTreeRootName' }
    end
    if node.type == 'message' then
      return { text = node.name, highlight = 'NeoTreeMessage' }
    end
    if node.type == 'comment' then
      return { text = node.name, highlight = 'Comment' }
    end
    local marks = (e.working and '  (checked out)' or '')
      .. (e.viewing and '  (viewing)' or '')
    return {
      text = ('%s  %s  %s%s'):format(e.revision, e.date, e.author, marks),
      highlight = e.viewing and 'NeoTreeGitAdded'
        or e.working and 'NeoTreeFileNameOpened' or 'NeoTreeFileName',
    }
  end,
}

-- commands -----------------------------------------------------------------

local function refresh() manager.refresh(M.name) end

-- file and revision of the node under the cursor (a comment line acts on
-- its revision)
local function selected(state)
  local node = state.tree:get_node()
  local rev = node and node.extra and node.extra.revision
  if rev and state.cvs_log_file then return state.cvs_log_file, rev end
end

M.commands = vim.tbl_extend('force',
  require('neo-tree.sources.common.commands'),
  {
    refresh = function(state)
      if state.cvs_log_file then logs[state.cvs_log_file] = nil end
      refresh()
    end,
    open = function(state)
      local file, rev = selected(state)
      local win = editor_win()
      if file and win then cvs_log.show_revision(file, rev, win) end
    end,
    cvs_log_tab = function(state)
      local file, rev = selected(state)
      if file then cvs_log.open_revision_in_tab(file, rev) end
    end,
    cvs_log_diff = function(state)
      local file, rev = selected(state)
      if file then cvs_log.diff_revision(file, rev, editor_win()) end
    end,
  })

local row = { { 'indent' }, { 'icon' }, { 'name' } }
M.default_config = {
  renderers = {
    directory = row, revision = row, comment = row,
    message = { { 'indent', with_markers = false }, { 'name' } },
  },
  window = {
    mappings = { t = 'cvs_log_tab', d = 'cvs_log_diff' },
  },
}

-- follow the editor window: remember it, show the log of what it shows
M.setup = function()
  local pending = false
  local group = api.nvim_create_augroup('neotree-cvs-log', { clear = true })
  api.nvim_create_autocmd({ 'WinEnter', 'BufWinEnter' }, {
    group = group,
    callback = function()
      local win = api.nvim_get_current_win()
      if not is_editor(win) then return end
      last_win[api.nvim_get_current_tabpage()] = win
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
