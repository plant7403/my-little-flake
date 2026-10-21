-- Modern sane defaults, grouped by concern.
-- If you add/change one here, also check autocmds.lua for any interactive overlap
-- (the selection-scoped 'list' and the opt-in format-on-save hook both mutate
-- options while you work).
--
-- Every option below carries a reason a reader can check with `:set opt?`,
-- `:h opt`, or the module that consumes it. Options that cannot be justified
-- are DELETED rather than parked — see the deleted block at the bottom.
-- guifont intentionally left unset: the terminal's font wins (avoid store/font
-- packing surprises).  See init.lua bootstrap for package.path.

-- File type detection (D10).
--
-- `:filetype plugin indent on` NEVER ran: the headless probe showed `:filetype`
-- printing nothing, so no ftplugin and no indent file was ever sourced for any
-- buffer. It lives here, not in init.lua, because options.lua is the FIRST
-- module init.lua requires — detection is therefore armed before treesitter.lua
-- and lsp.lua register their FileType autocmds, and so before the first
-- FileType event can fire.
--
-- 'syntax' is deliberately NOT switched on alongside it. plugins/treesitter.lua
-- owns highlighting for the two languages this config targets (C, Python) via
-- `vim.treesitter.start()`, and running the legacy engine under treesitter
-- double-highlights the same regions while costing startup time.
vim.cmd("filetype plugin indent on")

-- Number & UI
vim.opt.number = true
-- VS Code shows an ABSOLUTE line number plus a highlighted current line.
-- 'relativenumber' was the opposite of that: a counter that renumbers as you
-- move, which makes the absolute number hard to read and duplicates what the
-- active-line highlight already shows. This is a deliberate taste change from
-- the old config, not an oversight — pair it with 'cursorline' below.
vim.opt.relativenumber = false
vim.opt.cursorline = true
-- "number,line" highlights the number column and the text area, NOT the
-- screen-wide band, so the highlight stops at the text instead of flooding the
-- whole row including the gutter. Verified equal to the 0.12 default "both";
-- spelled out because the active-line contract is now load-bearing and should
-- be visible where 'cursorline' is set.
vim.opt.cursorlineopt = "number,line"
-- Four cells so the text never shifts sideways when a file passes 999 lines.
vim.opt.numberwidth = 4
-- "a" gives the mouse everything: wheel scroll, click-to-position, drag-select.
-- Ghostty forwards the events, and a terminal without them makes the editor feel
-- broken the moment a mouse is plugged in.
vim.opt.mouse = "a"
-- wl-copy is on PATH (see nvim.nix home.packages), so the system clipboard is
-- the one a VS Code user expects from <C-c>/<C-v>/middle-click paste.
vim.opt.clipboard = "unnamedplus"
-- Ghostty advertises 24-bit colour, so the theme gets real hex instead of a
-- 256-colour approximation.
vim.opt.termguicolors = true

-- Window split behaviour
-- New splits land below and to the right, so <C-w>v and <C-w>s move the eye the
-- same way the new window is placed.
vim.opt.splitbelow = true
vim.opt.splitright = true

-- Search behaviour
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.incsearch = true
vim.opt.hlsearch = true
-- Search continues from the end of the file instead of stopping dead, matching
-- VS Code. Without it, hitting `n` on the last match beeps (well, flashes) and
-- goes nowhere.
vim.opt.wrapscan = true
-- 'searchrelative' is a Vim option Neovim never implemented. Measured on
-- 0.12.5: `exists("+searchrelative")` is 0 and `set searchrelative=line` fails
-- with E518. Neovim's incremental search already keeps the match on the current
-- line, which is exactly "line". Setting it unconditionally would abort this
-- whole module — init.lua requires it under pcall — so it is applied only if a
-- future build ever gains the option.
if vim.fn.exists("+searchrelative") == 1 then
  vim.opt.searchrelative = "line"
end

-- Completion & popup
-- No auto-selection: Enter accepts what you TYPED, not the first candidate that
-- happened to be highlighted. pumheight 10 keeps the menu from swallowing a
-- 24-line Ghostty pane.
vim.opt.completeopt = "menuone,noselect"
vim.opt.pumheight = 10

-- Scroll offsets & gutters
-- 'scrolloff' was 8, which in a 24-row pane keeps 16 rows off screen while you
-- type — the line you are editing is the one thing you must always be able to
-- see. 4 leaves context without pushing the current line away. 'sidescrolloff'
-- stays deliberately higher: with 'wrap' off, horizontal context costs nothing.
vim.opt.scrolloff = 4
vim.opt.sidescrolloff = 8
-- 3 because lualine runs with globalstatus = true (see plugins/ui.lua), which
-- draws the status line once across the bottom of every window.
vim.opt.laststatus = 3
-- Mode is already in the lualine status line; the old double display above it
-- was two copies of the same word.
vim.opt.showmode = false
-- "yes" permanently reserved two cells of gutter even in a file with no signs
-- at all, and then widened again the moment the first warning appeared.
-- "auto" (the Neovim default) shows the column only when the buffer actually
-- has signs, so the text never jumps sideways mid-read.
vim.opt.signcolumn = "auto"
-- No wrap: C and Python are read as structure, and a 400-column decl stays on
-- one row instead of becoming five. 'linebreak' is FALSE on purpose — with
-- 'wrap' off it has no effect, so leaving it true only created a contradiction
-- that <A-z> would then have to toggle one side of. Both move or neither does.
vim.opt.wrap = false
vim.opt.linebreak = false
-- No spell squiggles in code: a flagged identifier is noise. Turn it on per
-- buffer with `:set spell` where prose is the actual work (markdown, docs).
vim.opt.spell = false

-- Undo / files
-- 250 ms, not the 4000 ms default: undo is persisted only after typing has
-- paused this long, so a crash mid-thought costs almost nothing while the
-- undofile is not being rewritten on every brief pause.
vim.opt.updatetime = 250
-- Bounds how long a mapping waits for the rest of its keys. The old Lua <Esc>
-- handler fed nothing back and is gone (D2), but any future <expr> remap
-- inherits this, and 400 ms keeps an unmapped prefix from feeling stuck.
vim.opt.timeoutlen = 400
-- Buffers survive leaving them, so :q switches files instead of erroring, and
-- so the closed-file ring in autocmds.lua has something to count.
vim.opt.hidden = true
-- :q on a modified buffer asks rather than silently discarding. VS Code asks
-- too, and losing an unsaved buffer to a stray :q is precisely the surprise
-- this rewrite is removing.
vim.opt.confirm = true
vim.opt.wildmenu = true
-- Spaces, four wide, for C and Python alike. Written as three lines because
-- 'shiftwidth' and 'tabstop' must agree for the Python indent scripts and a
-- disagreement is invisible until a file has both tabs and spaces.
vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
-- New lines inherit the previous line's indent, and nothing smarter: C braces
-- are not re-indented behind your back (see 'smartindent' in the deleted block).
vim.opt.autoindent = true
-- Undo survives :q. Together with the undolevels below this is what makes a
-- deep undo tree affordable at all.
vim.opt.undofile = true
-- The 1000-branch default silently discards the start of a long editing
-- session. This is a C/Python editing config, not a one-line-patch config.
vim.opt.undolevels = 9999
-- No foo.c~ and no .foo.c.swp next to the source. 'backup' and 'swapfile' are
-- already off by default in Neovim but 'writebackup' is ON by default and would
-- drop a backup copy on every single save, so all three are stated here.
vim.opt.backup = false
vim.opt.swapfile = false
vim.opt.writebackup = false

-- Backspace behaviour
-- Written out even though it matches the default, because it is load-bearing
-- for autoindent: without 'indent' in this list, backspace refuses to delete
-- the leading whitespace of a freshly indented line.
vim.opt.backspace = "indent,eol,start"

-- Whitespace rendering, scoped to a selection (see autocmds.lua).
--
-- 'list' was on globally, which paints a dot after EVERY trailing space and a
-- marker on EVERY tab in every line you are trying to read — a permanent
-- rendering cost for a feature that only matters while you are changing
-- whitespace. It is off here and switched on for the duration of a visual
-- selection, which autocmds.lua drives.
vim.opt.list = false
-- The glyphs used when it does switch on, and they have to be distinguishable
-- at a glance: a trailing space (·), a line end (¬), a continued over-long
-- line (›) and a non-breaking space (⍽) all look alike as plain dots, and
-- mistaking a NBSP for a space is a classic invisible Python indentation bug.
vim.opt.listchars = { eol = "¬", trail = "·", extends = "›", nbsp = "⍽" }

-- Folding stays OFF by design (C8): it constantly moves code out of view while
-- reading C and Python, and nothing in this config ever creates a fold anyway.
-- 'foldcolumn' is therefore 0 rather than an empty reserved gutter column. The
-- old `nvim_treesitter#foldexpr()` no longer exists in the post-rewrite
-- nvim-treesitter, so there is nothing to enable here; if folding is ever
-- wanted, set 'foldmethod' deliberately instead of half-wiring it in options.
vim.opt.foldcolumn = "0"

-- A soft right margin, so a long C line is visibly too long while you write it.
-- Deliberately soft: 'textwidth' stays unset, so no line is ever rewrapped.
vim.opt.colorcolumn = "100"

-- A literal space instead of the "~" end-of-buffer block: with 'hidden' on and
-- 'wrap' off, filled ~ rows read as real content in a short pane.
vim.opt.fillchars = { eob = " " }

-- Messaging & display
-- Quiets the informational noise that interrupts typing: 'a' the file list on
-- a filtering prompt, 'l' the "N lines" counts, 't'/'T' the filename echoed
-- into messages, 'o' the long-command notice, 'O' the filename a command-line
-- :edit reports. The intro banner and "Press ENTER" are deliberately left
-- alone: those two tell you something you cannot see anywhere else.
vim.opt.shortmess = "aoOtTlL"
-- Line/column readout, matching VS Code's status bar. With 'wrap' off there is
-- no on-screen cue for how far along a long line you are.
vim.opt.ruler = true
-- Ghostty shows this as the surface title, which is how you tell several panes
-- apart.
vim.opt.title = true

-- Live preview
-- Show the candidate line of `f`, `t`, `%` or a search AS YOU TYPE, without
-- moving the cursor to it. The default "nosplit" jumps to the match and back,
-- which reads as the editor flinching away from what you typed.
vim.opt.inccommand = "split"
-- Pick up external changes (git checkout, another tool formatting the file)
-- without a "file has changed, reload?" prompt.
vim.opt.autoread = true
-- 'autowrite'/'autowriteall' are deliberately NOT enabled. They save the buffer
-- behind your back the moment you switch buffers or run a :w-style command, so
-- a half-finished edit lands on disk — and in git — without you ever asking for
-- it. :w being explicit is not "weird"; an unrequested write is.

-- Bells (D17)
-- 'errorbells' was true, so an aborted or failed mapping rang the terminal
-- bell: an audible beep in Ghostty with no visible cause and no message.
vim.opt.errorbells = false
-- ... and every other visual bell the terminal could still receive is silenced
-- too. Already the 0.12 default; stated explicitly for the same reason as
-- 'backup'/'writebackup' above — the config depends on it.
vim.opt.belloff = "all"

-- Formatting while typing. Intent, per `:h 'formatoptions'`:
--   * no 'i'  — <CR> follows 'autoindent', never 'smartindent', so C braces are
--               not re-indented behind your back.
--   * no 't'  — trailing whitespace is not stripped while you type; the
--               BufWritePre trim in autocmds.lua does it once, on save, which is
--               where a change to your file belongs.
--   * no 'w' or 'a' — text you are typing is never re-wrapped automatically.
-- The comment-joining flags ('j', 'c', 'r') and the 'o'/'q' behaviour for `o`
-- and `gq` in visual mode are carried over unchanged from the previous config;
-- they are not what this rewrite is about.
vim.opt.formatoptions = "jcroql"

-- ---------------------------------------------------------------------------
-- Deleted options. Each was configured but did nothing, or configured the
-- opposite of what it appeared to. They are gone rather than commented out so
-- nobody re-adds them expecting them to work.
--
-- 'sessionoptions' (D15): "buffers,curdir,folds,tabpages,windows" was set while
-- nothing anywhere called mksession or sourced a session — a dead string that
-- made the config look session-aware. Session persistence is owned by
-- nvimcfg.plugins.persistence (C7); this file only re-emits the User autocmd
-- that module hangs off and requires no persistence module itself.
--
-- 'fileencoding': Neovim is always UTF-8. 'encoding' cannot be changed and
-- '&fileencoding' is empty by default, meaning "use 'encoding'", so setting it
-- to "utf-8" restated the default and implied a per-project choice that cannot
-- exist.
--
-- 'smartindent': measurably inert here. With 'formatoptions' deliberately
-- lacking 'i' (see above), probing <CR> at the end of a line ending in `{`
-- produces an identical, unindented new line with 'smartindent' on and off.
-- It advertised C-style re-indentation that never happened; now that
-- `filetype plugin indent on` actually runs, the real per-language indent comes
-- from the indent files instead.
--
-- 'diffopt': the old explicit "filler" silently dropped 'internal', 'closeoff'
-- and 'indent-heuristic' from the 0.12 default
-- ("internal,filler,closeoff,indent-heuristic,inline:char,linematch:40"), so
-- gitsigns hunks were diffed as whole lines and folded regions never closed as
-- they scrolled off. The default is the correct value, and restating a default
-- is precisely how the previous line went wrong.
