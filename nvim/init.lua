-- Basic settings
vim.opt.number = true           -- Show line numbers
vim.opt.expandtab = true        -- Use spaces instead of tabs
vim.opt.shiftwidth = 4          -- Indent by 2 spaces
vim.opt.tabstop = 4             -- A tab is 2 spaces
vim.opt.smartindent = true      -- Smart indentation
vim.opt.wrap = false            -- Don't wrap lines
vim.opt.termguicolors = true    -- Enable true color support
vim.opt.cursorline = true       -- Highlight current line
vim.opt.termguicolors = true
vim.o.mouse = "a"
vim.opt.clipboard = "unnamedplus"
vim.g.clipboard = 'osc52'       -- Enable global clipbaord between ssh sessions

-- no netrw: `nvim <dir>` gives an empty editor in that directory instead of
-- a file listing (neo-tree is the file browser, <leader>e)
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.api.nvim_create_autocmd('VimEnter', {
  callback = function()
    local dir = vim.fn.argv(0)
    if vim.fn.argc() ~= 1 or vim.fn.isdirectory(dir) == 0 then return end
    local dir_buf = vim.api.nvim_get_current_buf()
    vim.cmd.cd(vim.fn.fnameescape(dir))
    vim.cmd.enew()
    pcall(vim.api.nvim_buf_delete, dir_buf, { force = true })
    vim.cmd.argdelete('*')
  end,
})

vim.pack.add({ 'https://github.com/vague-theme/vague.nvim' })
vim.cmd.colorscheme('vague')

vim.pack.add({ 'https://github.com/m4xshen/smartcolumn.nvim' })

vim.pack.add({ 'https://codeberg.org/andyg/leap.nvim' })
vim.keymap.set({ 'n', 'x', 'o' }, 's', '<Plug>(leap)')
vim.keymap.set('n',               'S', '<Plug>(leap-from-window)')

vim.pack.add({
  {
    src = 'https://github.com/nvim-neo-tree/neo-tree.nvim',
    version = vim.version.range('3'),
  },
  -- dependencies
  'https://github.com/nvim-lua/plenary.nvim',
  'https://github.com/MunifTanjim/nui.nvim',
  -- optional, but recommended
  'https://github.com/nvim-tree/nvim-web-devicons',
})

-- paths to hide from finders, shared by neo-tree and snacks (gitignore
-- syntax): leading '/' anchors to the search root, trailing '/' matches
-- directories only
local finder_exclude = {
  '/build.*/', -- build.* dirs at the project root
  'CVS/',      -- CVS dirs at any depth
  '#*',        -- emacs autosave files (#Jakefile.js#) at any depth
}

local fd_exclude_args = {}
for _, e in ipairs(finder_exclude) do
  vim.list_extend(fd_exclude_args, { '--exclude', e })
end

-- CVS status column in neo-tree (see lua/cvs-status); :CvsStatus rescans
require('cvs-status').setup({})

local neotree_events = {
  {
    -- scan the shown tree once per root; later rescans come from
    -- :write, focus and :CvsStatus
    event = 'after_render',
    handler = function(state)
      if state.name == 'filesystem' and state.path then
        require('cvs-status').ensure(state.path)
      end
    end,
  },
}

require('neo-tree').setup({
  -- cvs_status: tree of only the CVS-changed files (lua/cvs-status/neotree.lua)
  -- tabs: tab pages with their windows, plus buffers (lua/neotree-tabs)
  -- cvs_log: cvs log of the file in the editor (lua/cvs-log/neotree.lua)
  sources = {
    'filesystem', 'buffers', 'git_status', 'cvs-status.neotree', 'neotree-tabs',
    'cvs-log.neotree',
  },
  -- views that < and > cycle through: CVS instead of Git, tabs + buffers
  -- in one view instead of neo-tree's buffers view, and the CVS log
  source_selector = {
    sources = {
      { source = 'filesystem' },
      { source = 'tabs' },
      { source = 'cvs_status' },
      { source = 'cvs_log' },
    },
  },
  event_handlers = neotree_events,
  filesystem = {
    -- `nvim .` opens an empty editor, not neo-tree (see the VimEnter
    -- autocmd below); <leader>e opens it when wanted
    hijack_netrw_behavior = 'disabled',
    components = {
      -- CVS status where there is one, else neo-tree's git status; the
      -- file name takes its colour from this component too
      git_status = function(config, node, state)
        local cvs = require('cvs-status').component(config, node, state)
        if cvs.text then return cvs end
        return require('neo-tree.sources.common.components')
          .git_status(config, node, state)
      end,
    },
    -- keep excluded dirs out of the fuzzy finder (/, #) results
    find_args = {
      fd = fd_exclude_args,
      fdfind = fd_exclude_args,
    },
  },
})
vim.keymap.set('n', '<leader>e', ':Neotree toggle<CR>', { silent = true })

-- neo-tree's divider: thin line like the other window separators, not
-- neo-tree's default solid block (fg == bg). Both fg and bg must be set,
-- else neo-tree replaces the group with its own
local function neotree_separator()
  local sep = vim.api.nvim_get_hl(0, { name = 'WinSeparator', link = false })
  local normal = vim.api.nvim_get_hl(0, { name = 'Normal', link = false })
  for _, g in ipairs({ 'NeoTreeWinSeparator', 'NeoTreeVertSplit' }) do
    vim.api.nvim_set_hl(0, g, { fg = sep.fg, bg = normal.bg })
  end
end
neotree_separator()
vim.api.nvim_create_autocmd('ColorScheme', { callback = neotree_separator })

vim.api.nvim_create_autocmd('VimEnter', {
  callback = function()
    vim.cmd([[set t_ut=]])
  end,
})

require('cvs-annotate').setup({
  enabled     = true,
  format      = ' %revision | %author | %date',
  cache_ttl   = 300,   -- 5 minutes
})

-- CVS log only as the neo-tree Log view (lua/cvs-log/neotree.lua), no panel
require('cvs-log').setup({ panel = false })
-- toggle the Log view: close the sidebar if it shows the log, else show it
vim.keymap.set('n', '<leader>l', function()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == 'neo-tree'
      and vim.b[buf].neo_tree_source == 'cvs_log' then
      return vim.cmd('Neotree close')
    end
  end
  vim.cmd('Neotree show cvs_log')
end, { silent = true, desc = 'Neo-tree: toggle CVS log view' })

require('cvs-zon-link').setup({})
vim.keymap.set('n', '<leader>u', ':CvsZonLink<CR>', { silent = true })

-- statusline (using lualine)
vim.o.showmode = false      -- lualine shows mode already
vim.o.cmdheight = 0         -- hide command line when not in use
vim.pack.add({ 'https://github.com/nvim-lualine/lualine.nvim' })
-- 'auto' theme, but with the current window's statusline easy to spot:
-- by default its middle part (section c) has the same colours as in other
-- windows. Active: brighter background (Visual's); inactive: dim text
local function lualine_theme()
  local theme = vim.deepcopy(require('lualine.themes.auto'))
  local function color(group, key)
    return vim.api.nvim_get_hl(0, { name = group, link = false })[key]
  end
  local function hex(n) return n and string.format('#%06x', n) end
  local active_bg = hex(color('Visual', 'bg'))
  local active_fg = hex(color('Normal', 'fg'))
  local dim_fg = hex(color('StatusLineNC', 'fg'))
  for mode, sections in pairs(theme) do
    if mode == 'inactive' then
      for _, s in pairs(sections) do s.fg = dim_fg or s.fg end
    elseif sections.c then
      sections.c.bg = active_bg or sections.c.bg
      sections.c.fg = active_fg or sections.c.fg
    end
  end
  return theme
end

require('lualine').setup {
  options = {
    icons_enabled = true,
    theme = lualine_theme(),
    component_separators = { left = '', right = ''},
    section_separators = { left = '', right = ''},
    disabled_filetypes = {
      statusline = {},
      winbar = {},
    },
    ignore_focus = {},
    always_divide_middle = true,
    always_show_tabline = true,
    globalstatus = false,
    refresh = {
      statusline = 1000,
      tabline = 1000,
      winbar = 1000,
      refresh_time = 16, -- ~60fps
      events = {
        'WinEnter',
        'BufEnter',
        'BufWritePost',
        'SessionLoadPost',
        'FileChangedShellPost',
        'VimResized',
        'Filetype',
        'CursorMoved',
        'CursorMovedI',
        'ModeChanged',
      },
    }
  },
  sections = {
    lualine_a = {'mode'},
    lualine_b = {'branch', 'diff', 'diagnostics'},
    lualine_c = {
      'filename',
      {
        function() return require('cvs-annotate').get_current_line_annotation() end,
        cond = function() return require('cvs-annotate').config.enabled end,
      },
    },
    lualine_x = {'encoding', 'fileformat', 'filetype'},
    lualine_y = {'progress'},
    lualine_z = {'location'}
  },
  inactive_sections = {
    lualine_a = {},
    lualine_b = {},
    lualine_c = {'filename'},
    lualine_x = {'location'},
    lualine_y = {},
    lualine_z = {}
  },
  tabline = {},
  winbar = {},
  inactive_winbar = {},
  extensions = {}
}

vim.pack.add({ 'https://github.com/lukas-reineke/virt-column.nvim' })
-- thin dotted guide, dimmer than NonText (#606079) but above bg (#141415)
vim.api.nvim_set_hl(0, 'VirtColumn', { fg = '#3c3c4a' })
require('virt-column').setup({
   char = '┊',
   highlight = 'VirtColumn',
   virtcolumn = '+1,80'
})

-- JS/TS LSP (vtsls): rename, extract, move-to-file, organize imports.
-- Built-in 0.12 keys: grn rename, gra code action/refactor (also on a
-- visual selection), grr references, gri implementation, K hover
vim.pack.add({
  'https://github.com/neovim/nvim-lspconfig', -- ships lsp/vtsls.lua
  'https://github.com/yioneko/nvim-vtsls',    -- :VtsExec, :VtsRename
})

-- npm -g may install into a nave node dir that is not on PATH
local vtsls_bin = vim.fn.exepath('vtsls')
if vtsls_bin == '' then
  local found = vim.fn.glob('/var/lib/nave/global/*/bin/vtsls', false, true)
  vtsls_bin = found[#found] or 'vtsls'
end

vim.lsp.config('vtsls', {
  cmd = { vtsls_bin, '--stdio' },
  -- a jsconfig/tsconfig marks the project; else lockfile/.git; else cwd
  -- (CVS trees like zon1 have neither, so open nvim from the tree root)
  root_dir = function(bufnr, on_dir)
    on_dir(vim.fs.root(bufnr, { 'jsconfig.json', 'tsconfig.json' })
      or vim.fs.root(bufnr, { 'package-lock.json', 'yarn.lock', '.git' })
      or vim.fn.getcwd())
  end,
  settings = {
    vtsls = { enableMoveToFileCodeAction = true },
    javascript = { updateImportsOnFileMove = { enabled = 'always' } },
    typescript = { updateImportsOnFileMove = { enabled = 'always' } },
  },
})
vim.lsp.enable('vtsls')

-- start renaming the new symbol right after "extract function/constant"
require('vtsls').config({ refactor_auto_rename = true })

vim.keymap.set('n', '<leader>co', '<cmd>VtsExec organize_imports<cr>',
  { desc = 'Organize imports' })
vim.keymap.set('n', '<leader>cR', '<cmd>VtsExec rename_file<cr>',
  { desc = 'Rename file and update imports' })

-- Window picker: big letter over each window, press it to pick. neo-tree's
-- `w` (open with window picker) uses it too
vim.pack.add({
  { src = 'https://github.com/s1n7ax/nvim-window-picker', version = vim.version.range('2') },
})
require('window-picker').setup({
  -- floating letters: statusline hints would fight lualine / cmdheight=0
  hint = 'floating-big-letter',
  filter_rules = {
    include_current_win = false,
    autoselect_one = true,
    bo = {
      filetype = { 'neo-tree', 'neo-tree-popup', 'notify', 'snacks_notif' },
      buftype = { 'terminal', 'quickfix' },
    },
  },
})
vim.keymap.set('n', '<leader>w', function()
  local win = require('window-picker').pick_window()
  if win then vim.api.nvim_set_current_win(win) end
end, { desc = 'Pick a window and jump to it' })

-- Copilot
vim.pack.add({ 'https://github.com/github/copilot.vim' })

-- ClaudeCode

vim.pack.add({
  "https://github.com/coder/claudecode.nvim",
  -- Optional: uncomment if you want the snacks.nvim terminal UI instead of native splits
  "https://github.com/folke/snacks.nvim",
})

require("claudecode").setup({
  terminal = {
    -- entering Claude's window stays in Normal mode (Ctrl+w w, scrolling
    -- work); press i to type. Default true switched to terminal mode on
    -- every focus, so leaving needed <C-\><C-n>
    auto_insert = false,
  },
})

vim.keymap.set("n", "<leader>ac", "<cmd>ClaudeCode<cr>", { desc = "Toggle Claude Code" })
vim.keymap.set("n", "<leader>af", "<cmd>ClaudeCodeFocus<cr>", { desc = "Focus Claude Code" })
vim.keymap.set("v", "<leader>as", "<cmd>ClaudeCodeSend<cr>", { desc = "Send selection to Claude" })

-- Snacks

require("snacks").setup({
  picker = {
    enabled = true,
    sources = {
      files = { exclude = finder_exclude },
      grep = { exclude = finder_exclude },
    },
  },
})

vim.keymap.set("n", "<leader>sg", function() Snacks.picker.grep() end, { desc = "Grep across files" })
vim.keymap.set("n", "<leader>sf", function() Snacks.picker.files() end, { desc = "Find files" })


