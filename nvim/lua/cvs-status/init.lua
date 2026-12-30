-- cvs-status: CVS working-copy status for neo-tree.
--
-- Status comes from `cvsu` (zon cvs_tools): it reads the local CVS/Entries
-- only, no server, ~0.3s for all of zon1. The tree shown in neo-tree is
-- rescanned when neo-tree opens or changes root, after each :write and
-- when nvim regains focus (e.g. after a cvs ci/up in another terminal).
-- Directories show the most important status found below them.

local M = {}

M.config = {
  cmd = { 'cvsu' },
  symbols = {
    M = '', A = '✚', R = '✖', L = '✖', C = '', ['?'] = '',
  },
  highlights = {
    M = 'NeoTreeGitModified',
    A = 'NeoTreeGitAdded',
    R = 'NeoTreeGitDeleted',
    L = 'NeoTreeGitDeleted',
    C = 'NeoTreeGitConflict',
    ['?'] = 'NeoTreeGitUntracked',
  },
}

-- cvsu type -> shown status; types not listed (S special, H hard link)
-- are ignored. L = lost: in CVS/Entries but deleted from disk
local CVSU_MAP = {
  M = 'M', O = 'M',  -- modified, older copy
  G = 'C',           -- result of merge (may hold conflict markers)
  A = 'A', R = 'R',  -- cvs add / cvs rm
  U = 'L', X = 'L',  -- lost file / lost directory
  ['?'] = '?', D = '?', -- unlisted file / directory
}

-- which status a directory shows when children differ
local PRIORITY = { C = 6, M = 5, A = 4, R = 3, L = 2, ['?'] = 1 }

local files = {}    -- abs path -> status
local dirs = {}     -- abs dir path -> strongest status below it
local roots = {}    -- scanned roots -> true
local running = {}  -- root -> true while cvsu runs
local again = {}    -- root -> true if a rescan was asked meanwhile

local function norm(p)
  return (vim.fs.normalize(p):gsub('(.)/$', '%1'))
end

local function under(path, root)
  return path == root or path:sub(1, #root + 1) == root .. '/'
end

local function is_cvs_dir(dir)
  return vim.uv.fs_stat(dir .. '/CVS/Entries') ~= nil
end

local function rebuild_dirs()
  dirs = {}
  for path, st in pairs(files) do
    local dir = vim.fs.dirname(path)
    while dir and is_cvs_dir(dir) do
      local cur = dirs[dir]
      if cur and PRIORITY[cur] >= PRIORITY[st] then break end
      dirs[dir] = st
      local parent = vim.fs.dirname(dir)
      if parent == dir then break end
      dir = parent
    end
  end
end

local function redraw()
  local ok, manager = pcall(require, 'neo-tree.sources.manager')
  if not ok then return end
  manager.redraw('filesystem')
  -- the changed-files-only view rebuilds its tree (cvs-status/neotree.lua)
  pcall(manager.refresh, 'cvs_status')
end

-- changed files (not the derived directory statuses) under root
function M.files_under(root)
  root = norm(root)
  local res = {}
  for path, st in pairs(files) do
    if under(path, root) then res[path] = st end
  end
  return res
end

-- Rescan the tree under root (async).
function M.scan(root)
  root = norm(root)
  if not is_cvs_dir(root) then return end
  if running[root] then again[root] = true return end
  if vim.fn.executable(M.config.cmd[1]) == 0 then
    vim.notify('[cvs-status] ' .. M.config.cmd[1] .. ' not found',
      vim.log.levels.WARN)
    return
  end
  running[root] = true
  roots[root] = true
  vim.system(M.config.cmd, { cwd = root, text = true },
    vim.schedule_wrap(function(res)
      running[root] = nil
      if res.code ~= 0 then
        vim.notify('[cvs-status] cvsu failed: ' .. vim.trim(res.stderr or ''),
          vim.log.levels.WARN)
      else
        local new = {}
        for line in (res.stdout or ''):gmatch('[^\n]+') do
          local t, rel = line:match('^(%S) (.+)$')
          if t and CVSU_MAP[t] then new[norm(root .. '/' .. rel)] = CVSU_MAP[t] end
        end
        local changed = false
        for path, st in pairs(files) do
          if under(path, root) and new[path] ~= st then
            files[path], changed = nil, true
          end
        end
        for path, st in pairs(new) do
          if files[path] ~= st then files[path], changed = st, true end
        end
        -- redraw only on change: a redraw fires neo-tree's after_render
        if changed then
          rebuild_dirs()
          redraw()
        end
      end
      if again[root] then
        again[root] = nil
        M.scan(root)
      end
    end))
end

-- Rescan every root scanned so far (or the ones holding path).
function M.rescan(path)
  for root in pairs(roots) do
    if not path or under(norm(path), root) then M.scan(root) end
  end
end

-- Scan root unless it, or a parent, was scanned already; cheap enough to
-- call on every neo-tree render.
function M.ensure(root)
  root = norm(root)
  for r in pairs(roots) do
    if under(root, r) then return end
  end
  M.scan(root)
end

-- revision of path recorded in CVS/Entries ('0' added, '-1.5' removed)
local function entry_rev(path)
  local f = io.open(vim.fs.dirname(path) .. '/CVS/Entries')
  if not f then return nil end
  local name, rev = vim.fs.basename(path), nil
  for line in f:lines() do
    local n, r = line:match('^/([^/]*)/([^/]*)/')
    if n == name then rev = r break end
  end
  f:close()
  return rev
end

-- New tab: base revision (read-only, left) vs the working file (right),
-- in diff mode. q in the left window closes the tab.
local function show_diff(path, lines, label)
  vim.cmd('tabnew ' .. vim.fn.fnameescape(path))
  local live_win = vim.api.nvim_get_current_win()
  vim.cmd('leftabove vnew')
  local base_win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  pcall(vim.api.nvim_buf_set_name, buf, path .. '@' .. label)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].filetype = vim.filetype.match({ filename = path }) or ''
  vim.bo[buf].modifiable = false
  vim.bo[buf].readonly = true
  vim.api.nvim_win_call(base_win, function() vim.cmd('diffthis') end)
  vim.api.nvim_win_call(live_win, function() vim.cmd('diffthis') end)
  vim.keymap.set('n', 'q', '<cmd>tabclose<cr>', { buffer = buf, silent = true })
  -- closing only the base side leaves the working file out of diff mode
  vim.api.nvim_create_autocmd('WinClosed', {
    pattern = tostring(base_win),
    once = true,
    callback = function()
      if vim.api.nvim_win_is_valid(live_win) then
        vim.api.nvim_win_call(live_win, function() vim.cmd('diffoff') end)
      end
    end,
  })
  vim.api.nvim_set_current_win(live_win)
end

-- Diff a file against the CVS revision it was checked out from.
function M.diff(path)
  path = norm(path)
  local dir, name = vim.fs.dirname(path), vim.fs.basename(path)
  if not is_cvs_dir(dir) then
    vim.notify('[cvs-status] not in a CVS directory: ' .. path,
      vim.log.levels.WARN)
    return
  end
  local rev = (entry_rev(path) or ''):gsub('^%-', '')
  if rev == '' or rev == '0' then
    -- unknown to CVS or added but not committed: no base revision
    return show_diff(path, {}, rev == '0' and 'added' or 'unknown')
  end
  vim.notify('[cvs-status] fetching ' .. name .. ' ' .. rev .. '…',
    vim.log.levels.INFO)
  vim.system({ 'cvs', '-Q', 'update', '-p', '-r', rev, name },
    { cwd = dir, text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        vim.notify('[cvs-status] cvs update -p -r ' .. rev .. ' failed: '
          .. vim.trim(res.stderr or ''), vim.log.levels.ERROR)
        return
      end
      local text = (res.stdout or ''):gsub('\n$', '')
      show_diff(path, vim.split(text, '\n', { plain = true }), rev)
    end))
end

function M.get(path)
  path = norm(path)
  return files[path] or dirs[path]
end

-- neo-tree component: same shape as the built-in git_status one.
function M.component(config, node, state)
  if node.type == 'message' then return {} end
  if node.type == 'directory' and config.hide_when_expanded
    and node:is_expanded() then
    return {}
  end
  local st = M.get(node.path)
  if not st then return {} end
  return { text = M.config.symbols[st] .. ' ', highlight = M.config.highlights[st] }
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})

  local group = vim.api.nvim_create_augroup('cvs-status', { clear = true })
  vim.api.nvim_create_autocmd('BufWritePost', {
    group = group,
    callback = function(ev) M.rescan(ev.file) end,
  })
  vim.api.nvim_create_autocmd('FocusGained', {
    group = group,
    callback = function() M.rescan() end,
  })

  vim.api.nvim_create_user_command('CvsStatus', function(o)
    M.scan(o.args ~= '' and vim.fn.fnamemodify(o.args, ':p') or vim.fn.getcwd())
  end, { nargs = '?', complete = 'dir', desc = 'Rescan CVS status (cvsu)' })

  vim.api.nvim_create_user_command('CvsDiff', function(o)
    M.diff(o.args ~= '' and vim.fn.fnamemodify(o.args, ':p')
      or vim.api.nvim_buf_get_name(0))
  end, { nargs = '?', complete = 'file',
    desc = 'Diff file against its CVS base revision' })
end

return M
