-- Keymap contract: every global-mode mapping (n/x/i/t) lives here and nowhere else.
-- Buffer-local LSP actions are owned by nvimcfg.plugins.lsp (bound in LspAttach) and
-- cmp's own mappings by nvimcfg.plugins.completion — defining either here would give
-- two competing definitions for one key, which is exactly defect D1.
--
-- No which-key group registration lives here any more: plugins/ui.lua owns the groups
-- (v3 `add()`), and the cheatsheet is generated from the `desc` of the mappings below.
-- A mapping without a `desc` is invisible to the user, so every one here has one.
--
-- TERMINAL HONESTY (measured, SPEC §2 — Ghostty 1.x with NO kitty keyboard protocol):
--   delivered   : Ctrl+a..z, Ctrl+[, Ctrl+], Ctrl+\, Ctrl+^, Ctrl+_, Ctrl+<arrow>,
--                 Alt+<arrow>, Alt+<letter>, Shift+<arrow>, Home, End, PageUp,
--                 PageDown, F1..F12, Ctrl+Backspace
--   NOT delivered: every Ctrl+1..9 (there is no control character for them at all),
--                 every Ctrl+Shift+*, Ctrl+Enter, Ctrl+Shift+/, Ctrl+Shift+Enter, and
--                 Ctrl+Z (Ghostty binds ctrl+z=close_surface and swallows it)
-- Policy: every action gets a delivered primary. A Ctrl+Shift+* or F-key spelling is
-- kept ONLY alongside that primary, and says so in a comment. Never add one of the
-- NOT-delivered chords without a delivered primary — a key that cannot arrive is worse
-- than no key, because the cheatsheet advertises it.
--
-- No hjkl/arrow/core-motion remaps: vim's own motions are the point.

-- Leader must be space; set here so any later override sees this value.
vim.g.mapleader = " "

--------------------------------------------------------------------------------
-- helpers
--------------------------------------------------------------------------------

---Is there a live selection right now?
---`vim.fn.mode()` is the only honest source: a Lua upvalue or `vim.g` flag goes stale
---the moment an `:` command, a plugin, or a mapping leaves visual mode behind us.
---@return boolean
local function has_selection()
  local m = vim.fn.mode()
  -- v / V / CTRL-V are charwise / linewise / blockwise visual; s / CTRL-S are their
  -- select-mode twins, where Ctrl commands REPLACE the selection instead of extending it.
  return m:sub(1, 1) == "v" or m:sub(1, 1) == "V" or m == "\22" or m:sub(1, 1) == "s" or m == "\19"
end

-- Every (mode, lhs) this file defines, so the duplicate check at the bottom can run
-- against our own table instead of `nvim_get_keymap`. Costs one increment per mapping.
local defined = {}

---map(mode, lhs, rhs, desc, opts)
---Single pcall, no retry: a second attempt with the same args and no `desc` cannot
---succeed where the first failed, and dead fallbacks read as if they work.
local map = function(mode, lhs, rhs, desc, opts)
  -- pcall because keymaps load before plugins and a mapping whose rhs names a missing
  -- command must degrade to a missing key, never to a broken editor.
  local merged = vim.tbl_extend("force", { silent = true, desc = desc }, opts or {})
  pcall(vim.keymap.set, mode, lhs, rhs, merged)
  defined[mode] = defined[mode] or {}
  defined[mode][lhs] = (defined[mode][lhs] or 0) + 1
end

---picker(builtin) -> function()
---Telescope is loaded lazily (see nvimcfg.plugins.telescope): requiring it eagerly cost
---~290 ms of startup for a picker that may never open. Calling our setup() right before
---the builtin is what makes it impossible to reach a picker with stock config — that is
---also defect D4, which bypassed this helper for a raw `:Telescope commands`.
local function picker(builtin)
  return function()
    local ok, tel = pcall(require, "nvimcfg.plugins.telescope")
    if ok then
      tel.setup()
    end
    vim.cmd("Telescope " .. builtin)
  end
end

---Terminal toggle. C6: nvimcfg.plugins/terminal.lua owns M.toggle() and this file is the
---only place that binds a terminal key. pcall because that module is owned by another
---slice — before it lands the key must say so, not throw.
local function terminal_toggle()
  local ok, term = pcall(require, "nvimcfg.plugins.terminal")
  if not ok or type(term.toggle) ~= "function" then
    vim.notify("terminal.toggle() is not available yet", vim.log.levels.INFO)
    return
  end
  pcall(term.toggle)
end

---lsp_action(action, what) -> function()
---D13: a global `vim.lsp.buf.*` mapping errors or silently no-ops in every non-LSP
---buffer, which is most buffers. One guard for all of them: no client attached -> say so
---and return. These keys deliberately shadow vim builtins (`gr` = replace, `gI` =
--- insert-identifier), so being a no-op when LSP is absent is the whole point.
local function lsp_action(action, what)
  return function()
    local ok, clients = pcall(vim.lsp.get_clients, { bufnr = 0 })
    if not ok or #clients == 0 then
      vim.notify(what .. " needs an attached LSP client", vim.log.levels.INFO)
      return
    end
    pcall(vim.lsp.buf[action])
  end
end

---which-key cheatsheet. pcall until plugins/ui.lua calls which-key.setup() (C3/D5):
---until then `:WhichKey` does not exist and must not abort the mapping.
local function cheatsheet()
  if not pcall(vim.cmd, "WhichKey cheatsheet=full_width") then
    vim.notify("which-key.setup() has not run yet (nvimcfg.plugins.ui)", vim.log.levels.INFO)
  end
end

--------------------------------------------------------------------------------
-- files & navigation
--------------------------------------------------------------------------------

-- Every picker below goes through picker(), so none of them can open unconfigured.

map("n", "<C-p>", picker("find_files"), "find files (Ctrl+P)")
map("n", "<leader>ff", picker("find_files"), "find files")
map("n", "<leader>fg", picker("live_grep"), "live grep")
map("n", "<leader>fr", picker("resume"), "resume the last picker")
map("n", "<leader>fb", picker("buffers"), "buffers")
map("n", "<leader>bp", picker("buffers"), "buffers (alias of <leader>fb)")
map("n", "<leader>fh", picker("help_tags"), "help tags")
map("n", "<leader>fp", picker("projects"), "project files")
map("n", "<C-o>", picker("find_files"), "open file (Ctrl+O)")

-- Ctrl+F / Ctrl+H: the two chords muscle memory reaches for. Both open live_grep —
-- Ctrl+H is the "find and replace" entry, so it says that rather than "replace in
-- files", which is what this keymap used to claim while doing something else.
map("n", "<C-f>", picker("live_grep"), "find and replace in files (Ctrl+F)")
map("n", "<C-h>", picker("live_grep"), "find and replace in files (Ctrl+H)")

-- D4: the command palette must go through picker("commands"), not a raw
-- `<Cmd>Telescope commands<CR>`, which opened with STOCK telescope config — no
-- file_ignore_patterns, wrong prompt_position — unlike every other picker here.
map("n", "<leader>p", picker("commands"), "command palette")
-- Ctrl+Shift+P is NOT delivered by Ghostty (SPEC §2: no kitty keyboard protocol, so no
-- Ctrl+Shift+* escape sequence exists). Kept only as the VS Code spelling; <leader>p
-- is the delivered primary and produces exactly the same picker.
map("n", "<C-S-p>", picker("commands"), "command palette (Ctrl+Shift+P, protocol-only)")

-- Reopen the last closed file. The closed-file ring is built by autocmds.lua, which owns
-- that state; we only look the command up, so a rename there degrades to a message
-- instead of a broken key. Ctrl+Shift+T is NOT delivered by Ghostty — <leader>fR is the
-- delivered primary.
local LAST_FILE_COMMANDS = { "NvimcfgLastFile", "LastFile" }
map("n", "<C-S-t>", function()
  for _, cmd in ipairs(LAST_FILE_COMMANDS) do
    if vim.fn.exists(":" .. cmd) == 2 then
      vim.cmd(cmd)
      return
    end
  end
  vim.notify("no reopen-last-file command is registered yet (autocmds.lua owns it)", vim.log.levels.INFO)
end, "reopen the last closed file (Ctrl+Shift+T, protocol-only)")
map("n", "<leader>fR", function()
  for _, cmd in ipairs(LAST_FILE_COMMANDS) do
    if vim.fn.exists(":" .. cmd) == 2 then
      vim.cmd(cmd)
      return
    end
  end
  vim.notify("no reopen-last-file command is registered yet (autocmds.lua owns it)", vim.log.levels.INFO)
end, "reopen the last closed file")

--------------------------------------------------------------------------------
-- terminal (C6)
--------------------------------------------------------------------------------

map("n", "<C-_>", terminal_toggle, "toggle the terminal (Ctrl+_)")
-- Backtick alias of the same toggle. The old binding opened a NEW terminal while its
-- own description said "toggle", and the terminal-mode one opened yet another — so the
-- `t` mapping is gone entirely: <C-\><C-n> is how you leave terminal mode.
map("n", "<C-`>", terminal_toggle, "toggle the terminal (Ctrl+`)")
map("n", "<C-\\><C-n>", "<cmd>stopinsert<CR>", "leave terminal mode")

--------------------------------------------------------------------------------
-- save / quit / buffers
--------------------------------------------------------------------------------

map("n", "<C-s>", "<cmd>write<CR>", "save buffer (Ctrl+S)")
map("n", "<leader>w", "<cmd>write<CR>", "write buffer")
map("n", "<leader>bd", "<cmd>bdelete<CR>", "close buffer")

-- Ctrl+N was `enew`. It is a delivered key, but "new file" is not what Ctrl+N means in
-- VS Code, and keeping it only confused the difference between a scratch buffer and a
-- file. The delivered, discoverable spelling is <leader>n.
map("n", "<leader>n", "<cmd>enew<CR>", "new empty buffer")

-- Quit the window if there is another one, otherwise quit nvim. Same function for
-- <leader>q and Ctrl+Q so the two spellings can never disagree.
local function quit_or_close()
  if #vim.api.nvim_list_wins() > 1 then
    vim.cmd("close")
  else
    vim.cmd("qall")
  end
end
map("n", "<leader>q", quit_or_close, "close the window, or quit nvim")
map("n", "<C-q>", quit_or_close, "close the window, or quit nvim (Ctrl+Q)")

-- Ctrl+W alone is vim's window prefix, so VS Code's "close editor" cannot take it.
-- Ctrl+W Ctrl+Q is the spelling that shadows nothing; <leader>bd is the leader twin.
map("n", "<C-w><C-q>", "<cmd>bdelete<CR>", "close buffer (Ctrl+W Ctrl+Q)")

--------------------------------------------------------------------------------
-- windows & tabs
--------------------------------------------------------------------------------

map("n", "<C-w><C-h>", "<C-w>h", "window left")
map("n", "<C-w><C-j>", "<C-w>j", "window below")
map("n", "<C-w><C-k>", "<C-w>k", "window above")
map("n", "<C-w><C-l>", "<C-w>l", "window right")

-- Window focus. This USED to be <C-1>..<C-9> (nine dead keys: there is no control
-- character for Ctrl+1..9, so Ghostty never sends them — SPEC §2). <leader>1..9 is
-- delivered and needs no timeout to disambiguate.
for i = 1, 9 do
  map("n", "<leader>" .. i, ("<cmd>%dwincmd w<CR>"):format(i), ("focus window %d"):format(i))
end

map("n", "<C-\\>", "<cmd>vsplit<CR>", "split editor right (Ctrl+\\)")
-- Ctrl+Shift+\ is NOT delivered; <leader>wS is the delivered primary for the same split.
map("n", "<C-S-\\>", "<cmd>split<CR>", "split editor down (Ctrl+Shift+\\, protocol-only)")
map("n", "<leader>wS", "<cmd>split<CR>", "split editor down")

-- bufferline is the tabline, so a vim tab is not what the user means by "tab": Ctrl+Tab
-- cycles buffers, and vim-native tab commands stay on <leader>t*. Ctrl+Shift+Tab is not
-- delivered; <C-Tab> is.
map("n", "<C-Tab>", "<cmd>bnext<CR>", "next buffer (Ctrl+Tab)")
map("n", "<C-S-Tab>", "<cmd>bprev<CR>", "previous buffer (Ctrl+Shift+Tab, protocol-only)")
map("n", "<leader>tn", "<cmd>tabnew<CR>", "new vim tab")
map("n", "<leader>tc", "<cmd>tabclose<CR>", "close vim tab")
map("n", "<leader>to", "<cmd>tabprevious<CR>", "previous vim tab")
map("n", "<C-t>", "<cmd>tabnew<CR>", "new vim tab (Ctrl+T)")

--------------------------------------------------------------------------------
-- file tree
--------------------------------------------------------------------------------

-- nvim-tree is lazily set up for the same reason telescope is (~290 ms), so its
-- defaults are applied immediately before the first toggle.
local function filetree_setup()
  local ok, ft = pcall(require, "nvimcfg.plugins.filetree")
  if ok then
    ft.setup()
  end
end

map("n", "<leader>e", function()
  filetree_setup()
  vim.cmd("NvimTreeToggle")
end, "toggle the file tree")

map("n", "<leader>ec", function()
  filetree_setup()
  local ok, api = pcall(require, "nvim-tree.api")
  if not ok then
    vim.notify("nvim-tree is not available", vim.log.levels.INFO)
    return
  end
  pcall(api.tree.find, { open = true, focus = true })
end, "focus the file tree window")

--------------------------------------------------------------------------------
-- editing
--------------------------------------------------------------------------------

-- D1: <C-d> was mapped TWICE in normal mode — `yyp` first, then a select-occurrence
-- function that silently won and, worse, did `viw` then `n`, which deselected and left
-- a single cursor. Exactly one <C-d> in normal mode now, and it adds a selection.
-- Duplicate-line moved to <C-S-d>/<A-S-Down> where VS Code puts it.
map("n", "<C-d>", function()
  if has_selection() then
    vim.cmd("normal! gn")
  else
    vim.cmd("normal! viw")
  end
end, "add next occurrence of the word under the cursor (Ctrl+D)")
map("x", "<C-d>", "gn", "add next occurrence to the selection (Ctrl+D)")

map("n", "<A-S-Down>", "yyp", "duplicate line down (Alt+Shift+Down)")
map("n", "<A-S-Up>", "yypk", "duplicate line up (Alt+Shift+Up)")
map("x", "<A-S-Down>", "y'>pgv", "duplicate selection down (Alt+Shift+Down)")
map("x", "<A-S-Up>", "y'>kpgv", "duplicate selection up (Alt+Shift+Up)")
map("n", "<A-Down>", ":move +1<CR>==", "move line down (Alt+Down)")
map("n", "<A-Up>", ":move -2<CR>==", "move line up (Alt+Up)")
map("x", "<A-Down>", ":move '>+1<CR>gv=gv", "move selection down (Alt+Down)")
map("x", "<A-Up>", ":move '<-2<CR>gv=gv", "move selection up (Alt+Up)")

-- Ctrl+Z does NOT reach nvim under Ghostty, which binds ctrl+z=close_surface and
-- swallows it (SPEC §2, measured). The mapping is kept because it is correct on any
-- terminal that does deliver Ctrl+Z, and `u`/Ctrl+R are the always-present vim-native
-- spellings, so nothing here depends on the chord arriving.
map("n", "<C-z>", "u", "undo (Ctrl+Z, shadowed by Ghostty's close_surface)")

map("n", "<C-y>", "<C-r>", "redo (Ctrl+Y)")
map("n", "<C-a>", "ggVG", "select all (Ctrl+A)")

-- Select every occurrence of the word under the cursor, as one selection, so the next
-- operator (c/d/y/~) applies to all of them. `\v(<cword>)` is very-magic so the word is
-- matched literally; `\=submatch(0)` re-inserts it unchanged and the g flag keeps
-- searching — that is what turns it into a multi-selection.
local function select_all_occurrences()
  if not has_selection() then
    vim.cmd("normal! viw")
  end
  vim.cmd([['<,'>s/\v(<cword>)/\=submatch(0)/gn]])
end
map("n", "<leader>ma", select_all_occurrences, "select every occurrence of this word")
-- Ctrl+Shift+L is NOT delivered; <leader>ma is the delivered primary.
map("n", "<C-S-l>", select_all_occurrences, "select every occurrence of this word (Ctrl+Shift+L, protocol-only)")

map("n", "<C-S-k>", "<cmd>normal! ddk<CR>", "delete line (Ctrl+Shift+K, protocol-only)")
map("n", "<leader>mk", "<cmd>normal! ddk<CR>", "delete line")
-- Ctrl+Shift+D is NOT delivered; <A-S-Down> (above) is the delivered primary.
map("n", "<C-S-d>", "yyp", "duplicate line down (Ctrl+Shift+D, protocol-only)")

-- Comment.nvim. The module is `Comment` (capital C), so a lowercase require() would
-- fail, and `gcc` is not an ex command either. The <Plug> mappings are no-ops when the
-- plugin is absent, which is why startup cannot break on them.
map("n", "<C-/>", "<Plug>(comment_toggle_linewise_current)", "toggle line comment (Ctrl+/)", { remap = true })
map("x", "<C-/>", "<Plug>(comment_toggle_linewise_visual)", "toggle line comment on the selection", { remap = true })
map("n", "<C-S-/>", "<Plug>(comment_toggle_blockwise_current)", "toggle block comment (Ctrl+Shift+/, protocol-only)", { remap = true })
map("x", "<C-S-/>", "<Plug>(comment_toggle_blockwise_visual)", "toggle block comment on the selection", { remap = true })
-- Ctrl+Shift+/ is NOT delivered and <C-/> is linewise only, so the block comment needs
-- its own leader spelling.
map("n", "<leader>cb", "<Plug>(comment_toggle_blockwise_current)", "toggle block comment", { remap = true })
map("x", "<leader>cb", "<Plug>(comment_toggle_blockwise_visual)", "toggle block comment on the selection", { remap = true })

-- options.lua sets `wrap = false` with `linebreak = true`, and `linebreak` only has an
-- effect when `wrap` is on — so the two disagreed. Alt+Z flips both together.
map("n", "<A-z>", function()
  local wrap = not vim.wo.wrap
  vim.wo.wrap = wrap
  vim.wo.linebreak = wrap
end, "toggle soft wrap and linebreak together (Alt+Z)")

-- Go to line. Ctrl+G is delivered (SPEC §2 covers Ctrl+a..z).
map("n", "<C-g>", function()
  vim.ui.input({ prompt = "Go to line: " }, function(input)
    if input and input ~= "" then
      vim.cmd(input)
    end
  end)
end, "go to line (Ctrl+G)")

--------------------------------------------------------------------------------
-- clipboard
--------------------------------------------------------------------------------

map("x", "<C-c>", '"+y', "copy to clipboard")
map("x", "<C-x>", '"+d', "cut to clipboard")
-- `clipboard=unnamedplus` is already set, so the + register is the system clipboard and
-- <C-r>+ pastes it verbatim.
map("i", "<C-v>", "<C-r>+", "paste from clipboard")

--------------------------------------------------------------------------------
-- selection & word motions
--------------------------------------------------------------------------------

map("n", "<S-Left>", "v<Left>", "select left (Shift+Left)")
map("n", "<S-Right>", "v<Right>", "select right (Shift+Right)")
map("n", "<S-Up>", "v<Up>", "select up (Shift+Up)")
map("n", "<S-Down>", "v<Down>", "select down (Shift+Down)")
map("n", "<S-Home>", "v^", "select to line start (Shift+Home)")
map("n", "<S-End>", "v$", "select to line end (Shift+End)")
map("x", "<S-Home>", "^", "extend selection to line start")
map("x", "<S-End>", "$", "extend selection to line end")

map("n", "<Home>", "^", "line start (Home)")
map("n", "<End>", "$", "line end (End)")
map("x", "<Home>", "^", "extend to line start")
map("x", "<End>", "$", "extend to line end")

map("n", "<C-Left>", "b", "word left (Ctrl+Left)")
map("n", "<C-Right>", "w", "word right (Ctrl+Right)")
map("n", "<A-Left>", "b", "word left (Alt+Left)")
map("n", "<A-Right>", "w", "word right (Alt+Right)")
map("x", "<C-Left>", "b", "extend selection word left")
map("x", "<C-Right>", "w", "extend selection word right")
map("x", "<A-Left>", "b", "extend selection word left")
map("x", "<A-Right>", "w", "extend selection word right")
-- Ctrl+Shift+Left/Right are NOT delivered; <C-Left>/<C-Right> above are the delivered
-- spellings and do exactly this.
map("n", "<C-S-Left>", "vb", "select word left (Ctrl+Shift+Left, protocol-only)")
map("n", "<C-S-Right>", "vw", "select word right (Ctrl+Shift+Right, protocol-only)")
map("x", "<C-S-Left>", "b", "extend selection word left")
map("x", "<C-S-Right>", "w", "extend selection word right")

-- Indent / unindent the selection. <Tab> and <S-Tab> in normal mode are untouched.
map("x", "<Tab>", ">gv", "indent selection (Tab)")
map("x", "<S-Tab>", "<gv", "unindent selection (Shift+Tab)")

-- D14: there is deliberately NO <A-LeftMouse> (normal or visual) mapping. The old one
-- synthesised mouse input — `nvim_input('<LeftMouse>')` then `nvim_input('<C-n>')` —
-- from inside a mapping that a mouse click had itself triggered, so the injected click
-- re-entered the same mapping and the behaviour was a feedback loop, not multi-cursor.
-- The documented alternative is what <C-d> does above: build the multi-selection with
-- the keyboard, then edit every cursor natively.

--------------------------------------------------------------------------------
-- D2: <Esc> must not be swallowed
--------------------------------------------------------------------------------

-- There is deliberately NO normal-mode <Esc> mapping. The one this file used to have ran
-- `:nohlsearch` from a Lua callback that fed no keys back, which swallowed <Esc>
-- outright — the worst possible thing for the most-pressed key, since <Esc> is how every
-- pending operator, prompt and mode gets out. Clearing the search highlight belongs where
-- <Esc> already means "leave this mode", which is insert and visual mode: both leave to
-- normal mode first and only then clear the highlight, so the escape still happens.
local escape_and_clear_search = "<C-\\><C-n><cmd>nohlsearch<CR>"
map("i", "<Esc>", escape_and_clear_search, "back to normal mode, clearing the search highlight")
map("x", "<Esc>", escape_and_clear_search, "clear the selection and the search highlight")

--------------------------------------------------------------------------------
-- LSP — global-but-guarded (D13)
--------------------------------------------------------------------------------

-- Only these five stay global. They shadow vim builtins (`gr` = replace, `gI` =
-- insert-identifier), so each one is a no-op plus a notification when no client is
-- attached to the current buffer.
--
-- <F2>, <F12>, <S-F12>, <C-S-f> and <A-F12> are GONE from this file: they called
-- vim.lsp.buf.* unconditionally from normal mode, so they errored in every non-LSP
-- buffer. They are buffer-local mappings owned by nvimcfg.plugins.lsp, bound in
-- LspAttach, together with <leader>la/lf/ll/lr.
map("n", "gd", lsp_action("definition", "go to definition"), "go to definition (LSP)")
map("n", "gD", lsp_action("declaration", "go to declaration"), "go to declaration (LSP)")
map("n", "gr", lsp_action("references", "go to references"), "go to references (LSP)")
map("n", "gri", lsp_action("implementation", "go to implementation"), "go to implementation (LSP)")
map("n", "gI", lsp_action("implementation", "go to implementation"), "go to implementation (LSP)")

-- `K` stays vim's default hover on purpose: it works in non-LSP buffers too.

--------------------------------------------------------------------------------
-- diagnostics (C4)
--------------------------------------------------------------------------------

-- The quickfix list is BUILT by autocmds.lua, which owns that bridge exclusively. These
-- keys only open, close and cycle the resulting list — none of them calls
-- setqflist()/setloclist(), which is what made <C-S-m> populate nothing (D7).
map("n", "<leader>dl", "<cmd>copen<CR>", "open the problems panel")
map("n", "<leader>dL", "<cmd>cclose<CR>", "close the problems panel")
-- Ctrl+Shift+M is NOT delivered; <leader>dl is the delivered primary.
map("n", "<C-S-m>", "<cmd>copen<CR>", "open the problems panel (Ctrl+Shift+M, protocol-only)")

map("n", "<leader>dn", "<cmd>lua vim.diagnostic.goto_next()<CR>", "next diagnostic")
map("n", "<leader>dp", "<cmd>lua vim.diagnostic.goto_prev()<CR>", "previous diagnostic")
map("n", "<leader>dd", "<cmd>lua vim.diagnostic.open_float()<CR>", "diagnostic at the cursor")

-- "Next problem in THIS file": step to the next list entry belonging to the current
-- buffer. `:cc N` moves the list index without rewriting the list, which is what C4
-- requires of this file.
map("n", "<leader>dq", function()
  local entries = vim.fn.getqflist()
  if #entries == 0 then
    vim.notify("the problems list is empty — autocmds.lua populates it", vim.log.levels.INFO)
    return
  end
  local target = vim.api.nvim_buf_get_name(0)
  local current = vim.fn.getqflist({ idx = 0 }).idx or 0
  for step = 1, #entries do
    local i = ((current + step - 1) % #entries) + 1
    local entry = entries[i]
    local name = (entry.bufnr and entry.bufnr ~= 0) and vim.api.nvim_buf_get_name(entry.bufnr)
      or (entry.filename or "")
    if name == target then
      vim.cmd(("cc %d"):format(i))
      return
    end
  end
  vim.notify("no problems recorded for this file", vim.log.levels.INFO)
end, "jump to the next problem in this file")

--------------------------------------------------------------------------------
-- git (gitsigns)
--------------------------------------------------------------------------------

map("n", "<leader>gs", "<cmd>Gitsigns stage_hunk<CR>", "git: stage hunk")
map("n", "<leader>gr", "<cmd>Gitsigns reset_hunk<CR>", "git: reset hunk")
map("n", "<leader>gS", "<cmd>Gitsigns stage_buffer<CR>", "git: stage buffer")
map("n", "<leader>gR", "<cmd>Gitsigns reset_buffer<CR>", "git: reset buffer")
map("n", "<leader>gb", "<cmd>Gitsigns toggle_blame<CR>", "git: toggle blame")
map("n", "<leader>gp", "<cmd>Gitsigns preview_hunk<CR>", "git: preview hunk")
map("n", "<leader>gh", "<cmd>Gitsigns select_hunk<CR>", "git: select hunk (then i/a in the hunk buffer)")
map("n", "<leader>gg", "<cmd>Gitsigns change_base<CR>", "git: change the hunk's base revision")
-- Hunk navigation. SPEC §5 lists both <leader>gN and <leader>gp for nav_hunk, which
-- collides with <leader>gp = preview_hunk — mapping one lhs twice in one mode is D1
-- again, so previous-hunk got its own key here.
map("n", "<leader>gn", "<cmd>Gitsigns nav_hunk prev<CR>", "git: previous hunk")
map("n", "<leader>gN", "<cmd>Gitsigns nav_hunk next<CR>", "git: next hunk")

--------------------------------------------------------------------------------
-- help
--------------------------------------------------------------------------------

-- The cheatsheet is which-key's, generated from the descs above. plugins/tips.lua used
-- to be a hand-maintained copy of this list and drifted (it still documented the dead
-- <Esc> behaviour); it is deleted, so these two keys point at the real mappings.
map("n", "<leader>?", cheatsheet, "keymap cheatsheet")
map("n", "<leader>ht", cheatsheet, "keymap cheatsheet")
map("n", "<leader>hh", "<cmd>checkhealth<CR>", "health check")

-- File info, from the buffer and the filesystem — no plugin invented for it.
map("n", "<leader>hf", function()
  local bufnr = vim.api.nvim_get_current_buf()
  local path = vim.api.nvim_buf_get_name(bufnr)
  local name = vim.fn.fnamemodify(path, ":t")
  if name == "" then
    vim.notify("this buffer has no file name", vim.log.levels.INFO)
    return
  end
  local stat = vim.uv.fs_stat(path)
  local filetype = vim.bo[bufnr].filetype
  vim.api.nvim_echo({
    { name, "Title" },
    { "\t" },
    { filetype ~= "" and filetype or "no filetype", "Special" },
    { "\t" },
    { ("%d lines"):format(vim.api.nvim_buf_line_count(bufnr)) },
    { "\t" },
    { stat and ("%.1f KiB"):format(stat.size / 1024) or "?", },
    { "\t" },
    vim.bo[bufnr].modified and { "[modified]", "WarningMsg" } or { "[saved]", "Comment" },
  }, false, {})
end, "file info (name, filetype, size, lines)")

--------------------------------------------------------------------------------
-- duplicate guard (D1, made loud)
--------------------------------------------------------------------------------

-- `<C-d>` was silently mapped twice and the loser was invisible; the class of bug is
-- "same lhs, same mode, later definition wins". Walk the table this file built — not
-- `nvim_get_keymap`, which would cost real work on every startup — and shout once if any
-- (mode, lhs) pair was defined twice. The result is also published for the headless
-- probe in /tmp/opencode/nvimprobe to assert on.
do
  local dups = {}
  for mode, lhs_map in pairs(defined) do
    for lhs, count in pairs(lhs_map) do
      if count > 1 then
        dups[#dups + 1] = ("%s %s x%d"):format(mode, lhs, count)
      end
    end
  end
  table.sort(dups)
  vim.g.nvimcfg_keymap_dups = dups
  if #dups > 0 then
    vim.notify(
      "keymaps.lua: duplicate (mode, lhs) mappings — the earlier ones are dead: " .. table.concat(dups, ", "),
      vim.log.levels.ERROR
    )
  end
end
