-- neo-tree source "cvs_status": a tree of only the files cvsu reports as
-- changed (the CVS analog of neo-tree's git_status source).
-- Enable it by listing 'cvs-status.neotree' in neo-tree's `sources`, then
-- :Neotree cvs_status

local renderer = require('neo-tree.ui.renderer')
local file_items = require('neo-tree.sources.common.file-items')
local manager = require('neo-tree.sources.manager')
local cs = require('cvs-status')

local M = {
  name = 'cvs_status',
  display_name = ' CVS ',
}

local function build(state)
  local root_path = vim.fs.normalize(state.path)
  local context = file_items.create_context()
  context.state = state
  local root = file_items.create_item(context, root_path, 'directory')
  root.loaded = true
  context.folders[root.path] = root

  local n = 0
  for path in pairs(cs.files_under(root_path)) do
    local ok, item = pcall(file_items.create_item, context, path)
    if ok then
      n = n + 1
      -- lost (deleted) files no longer exist on disk
      if item.type == 'unknown' then item.type = 'file' end
      -- an unlisted directory is shown as one entry, not expanded
      if item.type == 'directory' then item.loaded = true end
    end
  end
  root.name = (n > 0 and 'CVS changes in ' or 'CVS: no changes in ')
    .. vim.fn.fnamemodify(root_path, ':~')

  state.default_expanded_nodes = vim.tbl_keys(context.folders)
  file_items.advanced_sort(root.children, state)
  renderer.show_nodes({ root }, state)
end

M.navigate = function(state, path, path_to_reveal, callback)
  state.path = path or state.path or vim.fn.getcwd()
  state.dirty = false
  if path_to_reveal then renderer.position.set(state, path_to_reveal) end
  build(state)
  -- draw what is known now; if the rescan finds a change it refreshes us
  cs.scan(state.path)
  if type(callback) == 'function' then vim.schedule(callback) end
end

M.components = vim.tbl_deep_extend('force',
  require('neo-tree.sources.common.components'),
  { git_status = cs.component })

-- diff preview ---------------------------------------------------------------
-- A float beside the tree with the unified diff of the file under the
-- cursor; it follows the cursor and closes when you leave the tree.

local api = vim.api
local preview = { win = nil, buf = nil, path = nil, seq = 0 }
local preview_group = api.nvim_create_augroup('cvs-status-preview', { clear = true })

local function preview_open()
  return preview.win and api.nvim_win_is_valid(preview.win)
end

local function preview_close()
  api.nvim_clear_autocmds({ group = preview_group })
  if preview_open() then pcall(api.nvim_win_close, preview.win, true) end
  preview.win, preview.path = nil, nil
end

-- place the float next to the tree window, over the editor area
local function preview_geometry(state)
  local tree = state.winid
  local pos = api.nvim_win_get_position(tree)
  local tw = api.nvim_win_get_width(tree)
  local height = math.max(api.nvim_win_get_height(tree) - 2, 5)
  local col, width
  if pos[2] > 0 then -- tree on the right: preview to its left
    width = math.max(pos[2] - 3, 20)
    col = pos[2] - width - 2
  else
    col = pos[2] + tw + 1
    width = math.max(vim.o.columns - col - 2, 20)
  end
  return { relative = 'editor', row = pos[1], col = math.max(col, 0),
    width = width, height = height }
end

local function preview_set(state, title, lines, ft)
  if not (preview.buf and api.nvim_buf_is_valid(preview.buf)) then
    preview.buf = api.nvim_create_buf(false, true)
    vim.bo[preview.buf].bufhidden = 'wipe'
  end
  vim.bo[preview.buf].modifiable = true
  api.nvim_buf_set_lines(preview.buf, 0, -1, false, lines)
  vim.bo[preview.buf].modifiable = false
  vim.bo[preview.buf].filetype = ft or ''
  local cfg = preview_geometry(state)
  cfg.border, cfg.title, cfg.title_pos = 'rounded', ' ' .. title .. ' ', 'center'
  if preview_open() then
    api.nvim_win_set_config(preview.win, cfg)
  else
    cfg.style = 'minimal'
    preview.win = api.nvim_open_win(preview.buf, false, cfg)
    vim.wo[preview.win].wrap = false
  end
  api.nvim_win_set_buf(preview.win, preview.buf)
  api.nvim_win_set_cursor(preview.win, { 1, 0 })
end

-- show the diff of the node under the cursor (async; stale results dropped)
local function preview_update(state)
  if not (state.tree and api.nvim_win_is_valid(state.winid or -1)) then return end
  local node = state.tree:get_node()
  local path = node and node.path
  if not path or node.type == 'message' or path == preview.path then return end
  preview.path = path
  preview.seq = preview.seq + 1
  local seq = preview.seq
  local name = vim.fn.fnamemodify(path, ':~:.')
  if node.type == 'directory' then
    local st = cs.get(path)
    return preview_set(state, name, {
      st == '?' and 'new directory, unknown to CVS'
        or 'directory: select a file to see its diff',
    })
  end
  preview_set(state, name, { 'loading…' })
  cs.diff_lines(path, function(lines)
    if seq ~= preview.seq or not preview_open() then return end
    preview_set(state, name, lines, 'diff')
  end)
end

local function preview_toggle(state)
  if preview_open() then return preview_close() end
  preview.path = nil
  preview_update(state)
  api.nvim_create_autocmd('CursorMoved', {
    group = preview_group,
    buffer = state.bufnr,
    callback = function() preview_update(state) end,
  })
  -- leaving the tree (opening a file, another window) closes the preview
  api.nvim_create_autocmd({ 'BufLeave', 'WinLeave' }, {
    group = preview_group,
    buffer = state.bufnr,
    callback = function() vim.schedule(preview_close) end,
  })
end

local function preview_scroll(key)
  return function(state)
    if not preview_open() then return end
    api.nvim_win_call(preview.win, function()
      vim.cmd.normal({ args = { vim.keycode(key) }, bang = true })
    end)
  end
end

M.commands = vim.tbl_deep_extend('force',
  require('neo-tree.sources.common.commands'),
  {
    refresh = function() manager.refresh(M.name) end,
    cvs_diff = function(state)
      local node = state.tree:get_node()
      if node and node.type ~= 'directory' then
        preview_close()
        cs.diff(node.path)
      end
    end,
    cvs_diff_preview = preview_toggle,
    cvs_preview_down = preview_scroll('<C-d>'),
    cvs_preview_up = preview_scroll('<C-u>'),
    cvs_cancel = function(state)
      if preview_open() then return preview_close() end
      require('neo-tree.sources.common.commands').cancel(state)
    end,
  })

-- d previews the diff here instead of deleting the file (neo-tree's
-- global default); D opens the full side-by-side diff
M.default_config = {
  renderers = {},
  window = {
    mappings = {
      d = 'cvs_diff_preview',
      D = 'cvs_diff',
      ['<C-f>'] = 'cvs_preview_down',
      ['<C-b>'] = 'cvs_preview_up',
      ['<esc>'] = 'cvs_cancel',
    },
  },
}

M.setup = function() end

return M
