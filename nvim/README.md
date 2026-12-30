# Neovim config

Neovim 0.12+, plugins installed with the built-in `vim.pack` (versions pinned
in `nvim-pack-lock.json`). Leader is the default `\`.

Setup: `../init_linux.sh` installs nvim and links this directory to
`~/.config/nvim`. For JS/TS support also install the language server:

```sh
npm install -g @vtsls/language-server
```

## Contents

- [General](#general)
- [Tabs](#tabs)
- [Neo-tree sidebar](#neo-tree-sidebar)
  - [Files view](#files-view)
  - [Tabs & Buffers view](#tabs--buffers-view)
  - [CVS view](#cvs-view)
  - [Log view](#log-view)
- [CVS](#cvs)
- [JS/TS: LSP and refactoring](#jsts-lsp-and-refactoring)
- [Search](#search)
- [Motion](#motion)
- [AI](#ai)
- [Custom modules](#custom-modules)

## General

| | |
|---|---|
| Mouse | on everywhere (`mouse=a`) |
| Clipboard | system clipboard, works over SSH (OSC 52) |
| Column guide | thin dotted line at column 81 |
| Indent | 4 spaces |
| `nvim <dir>` / `nvim .` | Empty editor with `<dir>` as the working directory (no neo-tree, no netrw listing); `<leader>e` opens neo-tree |

## Tabs

No custom tab mappings; these are Neovim's built-in keys and commands.

| Key / command | Action |
|---|---|
| `gt` / `gT` | Next / previous tab |
| `{N}gt` | Go to tab N (e.g. `3gt`) |
| `g<Tab>` | Go to the last used tab |
| `<C-PageDown>` / `<C-PageUp>` | Next / previous tab |
| Click on a tab | Go to that tab (mouse is on) |
| `<C-w>T` | Move the current window to a new tab |
| `<C-w>gf` | Open the file under the cursor in a new tab |
| `:tabnew [file]` | Open a new tab (with a file) |
| `:tabclose` / `:tabonly` | Close this tab / close all other tabs |
| `:tabmove N` / `:tabmove +1` / `:tabmove -1` | Move the tab to position N / right / left |
| `:tab split` | Open the current buffer in a new tab |

Also opening things in a new tab:

- neo-tree Files view: `t` opens the file under the cursor in a new tab
- neo-tree [Log view](#log-view): `t` opens the revision in a new tab
- neo-tree [Tabs & Buffers view](#tabs--buffers-view): lists all tabs; `<cr>`
  goes to a tab / window, `d` closes it

## Neo-tree sidebar

Each tab has its own sidebar, opened and closed separately.

| Key | Action |
|---|---|
| `<leader>e` | Toggle the sidebar in this tab |
| `<` / `>` | Previous / next view: **Files → Tabs & Buffers → CVS → Log** |
| `?` | Show all keys of the current view |
| `q` | Close the sidebar |
| `R` | Refresh |

### Files view

The usual neo-tree file tree, plus a CVS status column (see [CVS](#cvs)).
`build.*` dirs at the root, `CVS/` dirs and `#emacs#` autosave files are kept
out of the `/` and `#` finders.

| Key | Action |
|---|---|
| `<cr>` / double-click | Open file / expand folder |
| `s` / `S` / `t` | Open in vertical split / horizontal split / new tab |
| `w` | Open in a window you pick (big letter over each window) |
| `P` | Preview (toggle) |
| `C` / `z` | Close folder / close all folders |
| `<bs>` / `.` | Go up a directory / make the folder under the cursor the root |
| `H` | Show / hide hidden files |
| `/` / `#` | Fuzzy find / fuzzy sort |
| `f` / `<C-x>` | Filter / clear filter |
| `D` | Fuzzy find directories |
| `a` / `A` | Add file / add directory |
| `d` | Delete |
| `r` / `b` | Rename / rename without the extension |
| `c` / `m` | Copy / move to a path |
| `y` / `x` / `p` | Copy / cut / paste |
| `i` | File details |
| `o` + `n`/`m`/`s`/`t`/`c`/`g`/`d` | Order by name / modified / size / type / created / git / diagnostics |

### Tabs & Buffers view

Two sections: **TABS** (every tab page with its windows; the current tab is
marked, the last used window in each tab highlighted) and **BUFFERS** (every
listed buffer). `[+]` marks unsaved changes. Updates itself as tabs, windows
and buffers change.

| Key | Action |
|---|---|
| `<cr>` on a tab / window | Go to that tab / window |
| `<cr>` on a buffer | Jump to the window showing it in this tab, else open it in the last used window |
| `d` on a tab / window | Close it (never the last tab; a window with unsaved changes stays open) |
| `d` on a buffer | Delete the buffer; windows showing it switch buffer instead of closing, asks before dropping unsaved changes |

### CVS view

Only the files `cvsu` reports as changed, with their folders expanded.

| Key | Action |
|---|---|
| `<cr>` | Open the file |
| `d` | Toggle the diff preview: a float beside the tree with the unified diff of the file under the cursor against its CVS base revision (unsaved edits included); follows the cursor, closes when you leave the tree |
| `<C-f>` / `<C-b>` | Scroll the diff preview down / up |
| `<esc>` | Close the diff preview |
| `D` | Full side-by-side diff in the editor window (see `:CvsDiff`) |
| `R` | Rescan |

### Log view

`cvs log` of the file in the last used editor window; follows the file you
switch to. Each revision shows number, date and author, with the commit
message below. `(checked out)` marks the revision in `CVS/Entries`,
`(viewing)` the one open in the editor. Logs are cached until `R`. A file not
committed yet shows `<new file>`.

| Key | Action |
|---|---|
| `<cr>` | Open the revision read-only in the editor window (`q` there brings the working file back) |
| `t` | Open the revision read-only in a new tab |
| `d` | Diff the revision against the working file |
| `R` | Fetch the log again |

Works on a commit message line too (acts on its revision). `<leader>l`
opens / closes this view directly.

## CVS

**Status in neo-tree.** Comes from `cvsu` (local `CVS/Entries` only, ~0.3s
for zon1). Rescanned when neo-tree opens a tree, after every `:w`, when nvim
regains focus, and on `:CvsStatus`. A folder shows the most important status
below it.

| Mark | Meaning | `cvsu` codes |
|---|---|---|
| modified icon | modified locally | `M`, `O` |
| conflict icon | result of a merge (may hold conflict markers) | `G` |
| `✚` | added (`cvs add`) | `A` |
| `✖` | removed (`cvs rm`), or deleted from disk but still in CVS | `R`, `U`, `X` |
| untracked icon | unknown to CVS | `?`, `D` |

**Keys and commands**

| Key / command | Action |
|---|---|
| `<leader>l` | Toggle the neo-tree [Log view](#log-view) for the current file |
| `<leader>u` / `:CvsZonLink` | Print the cvsweb URL of the current file and line |
| `:CvsDiff [file]` | In the current tab: working file in the editor window, base revision (read-only) in a split to its left, both in diff mode |
| `:CvsStatus [dir]` | Rescan CVS status now (e.g. after `cvs ci` / `cvs up` elsewhere) |
| `:CvsAnnotateToggle` | Show / hide the revision, author and date of the current line in the statusline |
| `:CvsAnnotateRefresh` / `:CvsAnnotateClear` | Re-fetch annotations for this file / clear the annotation cache |

## JS/TS: LSP and refactoring

`vtsls` (the TypeScript server VS Code uses) attaches to JS/TS files. Project
root: nearest `jsconfig.json`/`tsconfig.json`, else lockfile/`.git`, else the
directory nvim was started in, so start nvim from the root of a CVS tree.

| Key | Action |
|---|---|
| `gra` | Code actions / refactors: extract function or constant, move to file, convert import/export, ... (also on a visual selection) |
| `grn` | Rename symbol across files |
| `grr` | References |
| `gri` | Implementation |
| `grt` | Type definition |
| `gO` | Document symbols |
| `K` | Hover docs |
| `<C-s>` (insert) | Signature help |
| `[d` / `]d` | Previous / next diagnostic |
| `<leader>co` | Organize imports |
| `<leader>cR` | Rename the current file and update imports |
| `:VtsExec <cmd>` | Other vtsls commands (`fix_all`, `remove_unused`, `add_missing_imports`, `goto_source_definition`, ...) |

After "extract function/constant" nvim goes straight into renaming the new
symbol.

## Search

[snacks.nvim](https://github.com/folke/snacks.nvim) picker. Same excludes as
the neo-tree finders.

| Key | Action |
|---|---|
| `<leader>sf` | Find files |
| `<leader>sg` | Grep across files |

## Motion

[leap.nvim](https://codeberg.org/andyg/leap.nvim)

| Key | Action |
|---|---|
| `s` + 2 chars | Jump to a location in the window (normal, visual, operator-pending) |
| `S` + 2 chars | Jump to a location in another window |

[nvim-window-picker](https://github.com/s1n7ax/nvim-window-picker): a big
letter appears over each window; press it to pick (`<esc>` cancels). With
only one other window it is picked without asking. neo-tree, terminal and
quickfix windows are skipped.

| Key | Action |
|---|---|
| `<leader>w` | Pick a window and jump to it |
| `w` in neo-tree Files view | Open the file in the window you pick |

## AI

| Key | Action |
|---|---|
| `<leader>ac` | Toggle Claude Code ([claudecode.nvim](https://github.com/coder/claudecode.nvim)) |
| `<leader>af` | Focus Claude Code |
| `<leader>as` (visual) | Send selection to Claude |
| `<Tab>` (insert) | Accept Copilot suggestion |
| `<M-]>` / `<M-[>` (insert) | Next / previous Copilot suggestion |
| `<C-]>` (insert) | Dismiss Copilot suggestion |

## Custom modules

| Module | What it does |
|---|---|
| `lua/cvs-annotate` | CVS revision / author / date of the current line in the statusline |
| `lua/cvs-log` | CVS log API and the neo-tree Log view (`neotree.lua`); its standalone panel is off here (`panel = false`) |
| `lua/cvs-zon-link` | cvsweb link for the current line |
| `lua/cvs-status` | `cvsu` status for neo-tree, the CVS view (`neotree.lua`), `:CvsDiff` |
| `lua/neotree-tabs` | Tabs & Buffers view for neo-tree |
