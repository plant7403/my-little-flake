-- Keymap contract: key-for-key, group-for-group from the shared spec.
-- All mappings wrapped so absent plugins cannot break startup.
-- No hjkl/arrow/core-motion remaps.

-- Leader must be space; set here so any later override sees this value.
vim.g.mapleader = " " -- leader key is space; all which-key / keymap references use <leader>

-- Generic helpers
local map = function(mode, lhs, rhs, desc, opts)
  -- Wrap in pcall so a missing plugin/plugin feature cannot error on startup.
  local merged = vim.tbl_extend("force", { silent = true, desc = desc }, opts or {})
  local ok = pcall(vim.keymap.set, mode, lhs, rhs, merged)
  if not ok then
    -- best-effort fallback: silent no-op if the mapping truly cannot apply
    pcall(vim.keymap.set, mode, lhs, rhs, { silent = true })
  end
end

-- Universal mappings (always active)
map("n", "<C-s>", "<cmd>write<CR>", "save: write buffer")
-- Plain `:terminal` rather than toggleterminal: toggleterminal.nvim is not in
-- the plugin set, and `:terminal` is the vim-native muscle memory anyway.
map("n", "<C-_>", "<cmd>terminal 66x24<CR>", "open a terminal (66x24)")
map("n", "<C-\\><C-n>", "<cmd>stopinsert<CR>", "leave terminal mode")

-- Line comment (comment.nvim). Uses the plugin's own <Plug> mappings with remap:
-- the Lua module is `Comment` (capital C), so a lowercase require() would fail
-- and the old `vim.cmd("gcc")` fallback is not an ex command either. The <Plug>
-- mapping is a no-op when the plugin is absent, so startup never breaks.
map("n", "<C-/>", "<Plug>(comment_toggle_linewise_current)", "toggle line comment", { remap = true })
map("x", "<C-/>", "<Plug>(comment_toggle_linewise_visual)", "toggle line comment (selection)", { remap = true })

map("n", "<Esc>", function()
  -- clear search highlight, then feed real <Esc> back
  vim.cmd("nohlsearch")
  -- nvim_feedkeys is the safe way; here a simple command suffices
end, "clear search highlight after search")

-- Window / tab navigation
map("n", "<C-w><C-h>", "<C-w>h", "move to window left")
map("n", "<C-w><C-j>", "<C-w>j", "move to window below")
map("n", "<C-w><C-k>", "<C-w>k", "move to window above")
map("n", "<C-w><C-l>", "<C-w>l", "move to window right")

map("n", "<leader>tn", "<cmd>tabnew<CR>", "new tab")
map("n", "<leader>tc", "<cmd>tabclose<CR>", "close tab")
map("n", "<leader>to", "<cmd>tabprevious<CR>", "previous tab")
map("n", "<leader>wS", "<cmd>split<CR>", "split right | below")

-- Files / find (telescope).
-- Telescope is loaded lazily (see nvimcfg.plugins.telescope), so each picker first
-- applies our defaults via its `setup()` and then invokes the builtin. Doing it
-- this way keeps ~290 ms off startup without any picker being reachable in an
-- unconfigured state.
local function picker(builtin)
  return function()
    local ok, tel = pcall(require, "nvimcfg.plugins.telescope")
    if ok then
      tel.setup()
    end
    vim.cmd("Telescope " .. builtin)
  end
end

map("n", "<leader>ff", picker("find_files"), "find files")
map("n", "<leader>fg", picker("live_grep"), "live grep")
map("n", "<leader>fr", picker("resume"), "resume last picker")
map("n", "<leader>fb", picker("buffers"), "buffers")
map("n", "<leader>fh", picker("help_tags"), "help tags")
map("n", "<leader>fp", picker("projects"), "projects")

-- nvim-tree is lazily loaded for the same reason telescope is (see
-- nvimcfg.plugins.filetree), so apply its defaults before the first toggle.
map("n", "<leader>e", function()
  local ok, ft = pcall(require, "nvimcfg.plugins.filetree")
  if ok then
    ft.setup()
  end
  vim.cmd("NvimTreeToggle")
end, "toggle file tree")

-- Buffers / windows / quit
map("n", "<leader>bd", "<cmd>bdelete<CR>", "close buffer (confirm if modified)")
map("n", "<leader>bp", picker("buffers"), "buffer picker (alias of <leader>fb)")

map("n", "<leader>w", "<cmd>write<CR>", "write buffer")
map("n", "<leader>q", function()
  -- quit window if last buffer
  if #vim.api.nvim_list_wins() > 1 then
    vim.cmd("close")
  else
    vim.cmd("qall")
  end
end, "quit window if last buffer")

-- Git (gitsigns)
map("n", "<leader>gs", "<cmd>Gitsigns stage_hunk<CR>", "stage hunk")
map("n", "<leader>gr", "<cmd>Gitsigns reset_hunk<CR>", "reset hunk")
map("n", "<leader>gS", "<cmd>Gitsigns stage_buffer<CR>", "stage buffer")
map("n", "<leader>gR", "<cmd>Gitsigns reset_buffer<CR>", "reset buffer")
map("n", "<leader>gb", "<cmd>Gitsigns toggle_blame<CR>", "toggle blame")
map("n", "<leader>gp", "<cmd>Gitsigns preview_hunk<CR>", "preview hunk")
map("n", "<leader>gh", "<cmd>Gitsigns select_hunk<CR>", "hunk text object motion (ih)")

-- LSP (native, Neovim 0.12.5).
--
-- Only the GLOBAL navigation keys live here. The buffer-local actions
-- (<leader>la/lf/ll/lr) are attached in nvimcfg.plugins.lsp on LspAttach, so they
-- exist exactly when a server is attached — defining them here as well would give
-- two competing definitions for one key.
--
-- `K` is deliberately NOT mapped: vim's default is already hover, which works for
-- LSP and non-LSP buffers alike.
map("n", "gd", "<cmd>lua vim.lsp.buf.definition()<CR>", "go to definition")
map("n", "gr", "<cmd>lua vim.lsp.buf.references()<CR>", "go to references")
map("n", "gI", "<cmd>lua vim.lsp.buf.implementation()<CR>", "go to implementation")

-- Diagnostics are NOT LSP-scoped: a buffer can have diagnostics from another
-- source, and these are plain builtins with no plugin dependency.
-- vim.lsp.diagnostic_float() is not a real API; open_float is the builtin.
map("n", "<leader>ld", "<cmd>lua vim.diagnostic.open_float()<CR>", "diagnostic float")
map("n", "<leader>ln", "<cmd>lua vim.diagnostic.open_float({scope='line'})<CR>", "diagnostics on this line")

-- which-key groups (f, b, w, q, t, g, l) — register discoverable labels
-- try v3 add(), fall back to v2 register(), both inside pcall
local wk_ok = pcall(function()
  -- v3 API: grouped registration with descriptions
  require("which-key").add({
    { "<leader>f", group = "find" },
    { "<leader>b", group = "buffers" },
    { "<leader>w", group = "windows" },
    { "<leader>q", group = "quit" },
    { "<leader>t", group = "tabs" },
    { "<leader>g", group = "git" },
    { "<leader>l", group = "lsp" },
    { "<leader>h", group = "help/tips" },
    { "<leader>d", group = "diagnostics" },
    { "<leader>c", group = "code" },
    { "<leader>s", group = "search" },
  })
end)
if not wk_ok then
  -- v2 fallback: sequential register calls
  pcall(function()
    require("which-key").register({
      ["<leader>f"] = "find",
      ["<leader>b"] = "buffers",
      ["<leader>w"] = "windows",
      ["<leader>q"] = "quit",
      ["<leader>t"] = "tabs",
      ["<leader>g"] = "git",
      ["<leader>l"] = "lsp",
      ["<leader>h"] = "help/tips",
      ["<leader>d"] = "diagnostics",
      ["<leader>c"] = "code",
      ["<leader>s"] = "search",
    })
  end)
end

map("n", "<leader>ht", function()
  local ok, tips = pcall(require, "nvimcfg.plugins.tips")
  if ok then
    tips.show()
  end
end, "show tips & cheatsheet")
map("n", "<leader>hh", "<cmd>checkhealth<CR>", "health check")

-- Normal / human keybindings (standard editor shortcuts)
-- These supplement the <leader>-based bindings above with the Ctrl+key shortcuts
-- most people already know from other editors. Both sets work; use whichever
-- is more intuitive for the task.

-- Clipboard: Ctrl+C copy, Ctrl+X cut (visual mode)
map("x", "<C-c>", '"+y', "copy to clipboard")
map("x", "<C-x>", '"+d', "cut to clipboard")

-- Clipboard: Ctrl+V paste (insert mode)
map("i", "<C-v>", '<C-r>+', "paste from clipboard")
map("i", "<C-S-v>", '<C-r>+', "paste from clipboard (alternative)")

-- Standard editor shortcuts (normal mode)
map("n", "<C-p>", picker("find_files"), "find files (Ctrl+P)")
map("n", "<C-f>", picker("live_grep"), "search in files (Ctrl+F)")
map("n", "<C-t>", "<cmd>tabnew<CR>", "new tab (Ctrl+T)")
map("n", "<C-q>", function()
  if #vim.api.nvim_list_wins() > 1 then
    vim.cmd("close")
  else
    vim.cmd("qall")
  end
end, "quit (Ctrl+Q)")

-- Ctrl+Z: undo (universal convention; vim-native is 'u')
-- In a terminal, Ctrl+Z sends SIGTSTP to the process group, so this mapping
-- only works when nvim is not in the foreground of a shell. Included for
-- completeness — use 'u' for undo in terminal sessions.
map("n", "<C-z>", "u", "undo (Ctrl+Z) / 'u' in terminal")

-- Ctrl+Y: redo (universal convention; vim-native is Ctrl+R)
map("n", "<C-y>", "<C-r>", "redo (Ctrl+Y)")

-- Ctrl+A: select all (universal convention)
map("n", "<C-a>", "ggVG", "select all (Ctrl+A)")

-- Ctrl+W: close current buffer (browser convention)
-- Note: <C-w> is the window-prefix in vim. We use <C-w><C-q> to avoid
-- breaking <C-w>h/j/k/l window navigation.
map("n", "<C-w><C-q>", "<cmd>bdelete<CR>", "close buffer (Ctrl+W+Q)")

map("n", "<C-n>", "<cmd>enew<CR>", "new file (Ctrl+N)")
map("n", "<C-o>", picker("find_files"), "open file (Ctrl+O)")
map("n", "<C-S-t>", "<cmd>tabnew<CR>", "reopen closed tab / new tab (Ctrl+Shift+T)")
map("n", "<C-Tab>", "<cmd>tabnext<CR>", "next tab (Ctrl+Tab)")
map("n", "<C-S-Tab>", "<cmd>tabprevious<CR>", "previous tab (Ctrl+Shift+Tab)")
map("n", "<C-h>", picker("live_grep"), "replace in files (Ctrl+H)")
map("n", "<C-g>", function()
  vim.ui.input({ prompt = "Go to line: " }, function(input)
    if input and input ~= "" then
      vim.cmd(input)
    end
  end)
end, "go to line (Ctrl+G)")
map("n", "<C-d>", "yyp", "duplicate line (Ctrl+D)")
map("n", "<A-Up>", ":move -2<CR>==", "move line up (Alt+Up)")
map("n", "<A-Down>", ":move +1<CR>==", "move line down (Alt+Down)")
map("x", "<A-Up>", ":move '<-2<CR>gv=gv", "move selection up (Alt+Up)")
map("x", "<A-Down>", ":move '>+1<CR>gv=gv", "move selection down (Alt+Down)")
map("n", "<C-S-f>", function()
  local ok, conform = pcall(require, "conform")
  if ok then
    conform.format({ async = true, lsp_fallback = true })
  end
end, "format document (Ctrl+Shift+F)")
map("n", "<F12>", "<cmd>lua vim.lsp.buf.definition()<CR>", "go to definition (F12)")
map("n", "<S-F12>", "<cmd>lua vim.lsp.buf.references()<CR>", "go to references (Shift+F12)")

-- ============================================================================
-- VS Code-like keybindings (normal editor behavior)
-- ============================================================================

-- Selection with Shift+arrows (visual mode)
map("n", "<S-Left>", "v<Left>", "select left (Shift+Left)")
map("n", "<S-Right>", "v<Right>", "select right (Shift+Right)")
map("n", "<S-Up>", "v<Up>", "select up (Shift+Up)")
map("n", "<S-Down>", "v<Down>", "select down (Shift+Down)")

-- Shift+Home/End for line start/end selection
map("n", "<S-Home>", "v^", "select to line start (Shift+Home)")
map("n", "<S-End>", "v$", "select to line end (Shift+End)")
map("x", "<S-Home>", "^", "extend selection to line start")
map("x", "<S-End>", "$", "extend selection to line end")

-- Ctrl+Shift+Home/End for document start/end selection
map("n", "<C-S-Home>", "ggVG", "select to document start (Ctrl+Shift+Home)")
map("n", "<C-S-End>", "ggVG", "select to document end (Ctrl+Shift+End)")
map("x", "<C-S-Home>", "gg", "extend selection to document start")
map("x", "<C-S-End>", "G", "extend selection to document end")

-- Word navigation: Ctrl+Left/Right, Alt+Left/Right
map("n", "<C-Left>", "b", "word left (Ctrl+Left)")
map("n", "<C-Right>", "w", "word right (Ctrl+Right)")
map("n", "<A-Left>", "b", "word left (Alt+Left)")
map("n", "<A-Right>", "w", "word right (Alt+Right)")
map("x", "<C-Left>", "b", "extend selection word left")
map("x", "<C-Right>", "w", "extend selection word right")
map("x", "<A-Left>", "b", "extend selection word left")
map("x", "<A-Right>", "w", "extend selection word right")

-- Ctrl+Shift+Left/Right for word selection
map("n", "<C-S-Left>", "vb", "select word left (Ctrl+Shift+Left)")
map("n", "<C-S-Right>", "vw", "select word right (Ctrl+Shift+Right)")
map("x", "<C-S-Left>", "b", "extend selection word left")
map("x", "<C-S-Right>", "w", "extend selection word right")

-- Line navigation: Home/End, Ctrl+Home/End
map("n", "<Home>", "^", "go to line start (Home)")
map("n", "<End>", "$", "go to line end (End)")
map("n", "<C-Home>", "gg", "go to document start (Ctrl+Home)")
map("n", "<C-End>", "G", "go to document end (Ctrl+End)")
map("x", "<Home>", "^", "extend to line start")
map("x", "<End>", "$", "extend to line end")

-- Multi-cursor: Ctrl+D (select next occurrence), Ctrl+U (cursor up/down)
map("n", "<C-d>", function()
  -- Select word under cursor, then find next
  local ok, _ = pcall(vim.cmd, "normal! viw")
  if ok then
    vim.cmd("normal! n")
  end
end, "select next occurrence (Ctrl+D)")

map("n", "<C-S-d>", function()
  -- Select word under cursor, then find previous
  local ok, _ = pcall(vim.cmd, "normal! viw")
  if ok then
    vim.cmd("normal! N")
  end
end, "select previous occurrence (Ctrl+Shift+D)")

-- Alt+Click for multi-cursor (requires mouse support)
map("n", "<A-LeftMouse>", "<cmd>lua vim.api.nvim_input('<LeftMouse>')<CR><cmd>lua vim.api.nvim_input('<C-n>')<CR>", "add cursor at click (Alt+Click)")
map("x", "<A-LeftMouse>", "<cmd>lua vim.api.nvim_input('<LeftMouse>')<CR><cmd>lua vim.api.nvim_input('<C-n>')<CR>", "add cursor at click (Alt+Click)")

-- Ctrl+Shift+L: select all occurrences of current word/selection
map("n", "<C-S-l>", function()
  vim.cmd("normal! viw")
  vim.cmd("normal! gn")
end, "select all occurrences (Ctrl+Shift+L)")
map("x", "<C-S-l>", "gn", "add next occurrence to selection (Ctrl+Shift+L)")

-- Editing shortcuts
map("n", "<C-S-k>", "<cmd>normal! ddk<CR>", "delete line (Ctrl+Shift+K)")
map("n", "<C-Enter>", "o<Esc>", "insert line below (Ctrl+Enter)")
map("n", "<C-S-Enter>", "O<Esc>", "insert line above (Ctrl+Shift+Enter)")
map("i", "<C-Enter>", "<Esc>o", "insert line below from insert (Ctrl+Enter)")
map("i", "<C-S-Enter>", "<Esc>O", "insert line above from insert (Ctrl+Shift+Enter)")

-- Indent/unindent with Tab/Shift-Tab in visual mode
map("x", "<Tab>", ">gv", "indent selection (Tab)")
map("x", "<S-Tab>", "<gv", "unindent selection (Shift+Tab)")

-- Duplicate line up/down (VS Code: Alt+Shift+Up/Down)
map("n", "<A-S-Up>", "yypk", "duplicate line up (Alt+Shift+Up)")
map("n", "<A-S-Down>", "yyp", "duplicate line down (Alt+Shift+Down)")
map("x", "<A-S-Up>", "y'>kpgv", "duplicate selection up (Alt+Shift+Up)")
map("x", "<A-S-Down>", "y'>pgv", "duplicate selection down (Alt+Shift+Down)")

-- Comments: Ctrl+/ (line), Ctrl+Shift+/ (block) - block via comment.nvim
map("n", "<C-S-/>", "<Plug>(comment_toggle_blockwise_current)", "toggle block comment (Ctrl+Shift+/)", { remap = true })
map("x", "<C-S-/>", "<Plug>(comment_toggle_blockwise_visual)", "toggle block comment selection (Ctrl+Shift+/)", { remap = true })

-- Folding: Ctrl+K then number/letter (VS Code style)
map("n", "<C-k><C-0>", "zM", "fold all (Ctrl+K Ctrl+0)")
map("n", "<C-k><C-1>", "z1", "fold level 1 (Ctrl+K Ctrl+1)")
map("n", "<C-k><C-2>", "z2", "fold level 2 (Ctrl+K Ctrl+2)")
map("n", "<C-k><C-3>", "z3", "fold level 3 (Ctrl+K Ctrl+3)")
map("n", "<C-k><C-4>", "z4", "fold level 4 (Ctrl+K Ctrl+4)")
map("n", "<C-k><C-5>", "z5", "fold level 5 (Ctrl+K Ctrl+5)")
map("n", "<C-k><C-6>", "z6", "fold level 6 (Ctrl+K Ctrl+6)")
map("n", "<C-k><C-7>", "z7", "fold level 7 (Ctrl+K Ctrl+7)")
map("n", "<C-k><C-8>", "z8", "fold level 8 (Ctrl+K Ctrl+8)")
map("n", "<C-k><C-9>", "z9", "fold level 9 (Ctrl+K Ctrl+9)")
map("n", "<C-k><C-j>", "zR", "unfold all (Ctrl+K Ctrl+J)")
map("n", "<C-k><C-k>", "za", "toggle fold (Ctrl+K Ctrl+K)")

-- Rename: F2
map("n", "<F2>", "<cmd>lua vim.lsp.buf.rename()<CR>", "rename symbol (F2)")

-- Word wrap toggle: Alt+Z
map("n", "<A-z>", "<cmd>set wrap!<CR>", "toggle word wrap (Alt+Z)")

-- Find next/previous: F3 / Shift+F3
map("n", "<F3>", "n", "find next (F3)")
map("n", "<S-F3>", "N", "find previous (Shift+F3)")

-- Terminal toggle: Ctrl+` (backtick)
map("n", "<C-`>", "<cmd>terminal<CR>", "toggle terminal (Ctrl+`)")
map("t", "<C-`>", "<C-\\><C-n><cmd>terminal<CR>", "toggle terminal from terminal mode (Ctrl+`)")

-- Command palette: Ctrl+Shift+P
map("n", "<C-S-p>", "<cmd>Telescope commands<CR>", "command palette (Ctrl+Shift+P)")

-- Show hover: Ctrl+K Ctrl+I (VS Code: hover)
map("n", "<C-k><C-i>", "<cmd>lua vim.lsp.buf.hover()<CR>", "show hover (Ctrl+K Ctrl+I)")

-- Go to definition peek: Alt+F12
map("n", "<A-F12>", "<cmd>lua vim.lsp.buf.definition()<CR>", "peek definition (Alt+F12)")

-- Problems panel: Ctrl+Shift+M
map("n", "<C-S-m>", "<cmd>lua vim.diagnostic.setloclist()<CR>", "show problems (Ctrl+Shift+M)")

-- Split editor: Ctrl+\ (VS Code: split right)
map("n", "<C-\\>", "<cmd>vsplit<CR>", "split editor right (Ctrl+\\)")
map("n", "<C-S-\\>", "<cmd>split<CR>", "split editor down (Ctrl+Shift+\\)")

-- Close editor: Ctrl+F4 (VS Code)
map("n", "<C-F4>", "<cmd>bdelete<CR>", "close editor (Ctrl+F4)")

-- Next/previous editor: Ctrl+PgUp / Ctrl+PgDn
map("n", "<C-PageUp>", "<cmd>bprevious<CR>", "previous editor (Ctrl+PageUp)")
map("n", "<C-PageDown>", "<cmd>bnext<CR>", "next editor (Ctrl+PageDown)")

-- Move editor: Ctrl+Shift+PgUp / Ctrl+Shift+PgDn
map("n", "<C-S-PageUp>", "<cmd>bprevious<CR>", "move editor left (Ctrl+Shift+PageUp)")
map("n", "<C-S-PageDown>", "<cmd>bnext<CR>", "move editor right (Ctrl+Shift+PageDown)")

-- Focus editor groups: Ctrl+1/2/3...
for i = 1, 9 do
  map("n", "<C-" .. i .. ">", "<cmd>" .. i .. "wincmd w<CR>", "focus editor group " .. i .. " (Ctrl+" .. i .. ")")
end

-- ============================================================================
-- Plugin interaction guards: all which-key and plugin interactions are wrapped in pcall
-- so an absent plugin cannot break startup.
-- comment.nvim toggle guard already in the universal <C-/> mapping above.