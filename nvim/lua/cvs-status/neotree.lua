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

M.commands = vim.tbl_deep_extend('force',
  require('neo-tree.sources.common.commands'),
  {
    refresh = function() manager.refresh(M.name) end,
    cvs_diff = function(state)
      local node = state.tree:get_node()
      if node and node.type ~= 'directory' then cs.diff(node.path) end
    end,
  })

-- d diffs here instead of deleting the file (neo-tree's global default)
M.default_config = {
  renderers = {},
  window = { mappings = { d = 'cvs_diff' } },
}

M.setup = function() end

return M
