-- neotree-shared: make neo-tree's sidebar act as one sidebar for all tabs.
--
-- A Vim window belongs to a single tab and neo-tree keeps one state per
-- tab, so a literally shared window is impossible. Instead:
--   * open it (any way: toggle, :Neotree, ...) and every tab you enter gets
--     it too; close it in any tab and it closes in all of them
--   * entering a tab shows the same view (files / tabs / CVS) at the same
--     width, and in the file view the same folders expanded

local M = {}

local api = vim.api

local shared = {
  open = false,       -- sidebar should be shown in every tab
  source = 'filesystem',
  width = nil,
  expanded = nil,     -- filesystem: expanded directory paths
}
local closing = false -- we are closing sidebars ourselves

-- the neo-tree sidebar window of a tab, and the source shown in it
local function sidebar(tab)
  for _, win in ipairs(api.nvim_tabpage_list_wins(tab or 0)) do
    local buf = api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == 'neo-tree'
      and vim.b[buf].neo_tree_position ~= 'current'
      and api.nvim_win_get_config(win).relative == '' then
      return win, vim.b[buf].neo_tree_source
    end
  end
end

-- remember the current tab's sidebar so the next tab can copy it
local function snapshot()
  local win, source = sidebar()
  if not win then return end
  shared.source = source or shared.source
  shared.width = api.nvim_win_get_width(win)
  if source == 'filesystem' then
    local state = require('neo-tree.sources.manager').get_state('filesystem')
    if state.tree then
      shared.expanded = require('neo-tree.ui.renderer')
        .get_expanded_nodes(state.tree)
    end
  end
end

local function under(path, root)
  return path == root or path:sub(1, #root + 1) == root .. '/'
end

-- show the shared sidebar in the current tab, matching the last one
local function sync()
  if not shared.open then return end
  local manager = require('neo-tree.sources.manager')
  local win, source = sidebar()
  local src = shared.source

  if src == 'filesystem' and shared.expanded then
    local state = manager.get_state('filesystem')
    local root = vim.fs.normalize(state.path or vim.fn.getcwd())
    state.force_open_folders = vim.tbl_filter(function(p)
      return under(p, root)
    end, shared.expanded)
    state.neotree_shared_clear = true -- cleared after the next render
  end

  if win and source == src then
    if src == 'filesystem' then manager.refresh('filesystem') end
  else
    require('neo-tree.command').execute({ action = 'show', source = src })
  end

  if shared.width then
    vim.schedule(function()
      local w = sidebar()
      if w then pcall(api.nvim_win_set_width, w, shared.width) end
    end)
  end
end

local function close_all()
  closing = true
  for _, tab in ipairs(api.nvim_list_tabpages()) do
    local win = sidebar(tab)
    if win then pcall(api.nvim_win_close, win, true) end
  end
  closing = false
end

-- <leader>e: open the sidebar in all tabs, or close it in all tabs
function M.toggle()
  if sidebar() then
    snapshot()
    shared.open = false
    close_all()
  else
    shared.open = true
    require('neo-tree.command').execute({ action = 'focus', source = shared.source })
    if shared.width then
      vim.schedule(function()
        local w = sidebar()
        if w then pcall(api.nvim_win_set_width, w, shared.width) end
      end)
    end
  end
end

-- neo-tree event handlers, for neo-tree's setup({ event_handlers = ... })
M.event_handlers = {
  {
    event = 'neo_tree_window_after_open',
    handler = function() shared.open = true end,
  },
  {
    -- keep view and width when closed with q too, not only <leader>e
    event = 'neo_tree_window_before_close',
    handler = function() if not closing then snapshot() end end,
  },
  {
    -- closed from inside neo-tree (q, :Neotree close): close everywhere.
    -- Switching views also closes the old one, so only act if this tab
    -- is left without a sidebar.
    event = 'neo_tree_window_after_close',
    handler = function(args)
      if closing then return end
      vim.schedule(function()
        if not api.nvim_tabpage_is_valid(args.tabid) or sidebar(args.tabid) then
          return
        end
        shared.open = false
        close_all()
      end)
    end,
  },
  {
    -- force_open_folders would keep re-expanding folders on every
    -- refresh; it is only meant for the first render after a tab switch
    event = 'after_render',
    handler = function(state)
      if state.neotree_shared_clear then
        state.neotree_shared_clear = nil
        state.force_open_folders = nil
      end
    end,
  },
}

function M.setup()
  local group = api.nvim_create_augroup('neotree-shared', { clear = true })
  api.nvim_create_autocmd('TabLeave', { group = group, callback = snapshot })
  api.nvim_create_autocmd('TabEnter', {
    group = group,
    callback = function() vim.schedule(sync) end,
  })
end

return M
