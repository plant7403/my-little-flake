-- Modern sane defaults, grouped by concern.
-- If you add/change one here, also check autocmds.lua for any interactive overlap.
-- guifont intentionally left unset: the terminal's font wins (avoid store/font
-- packing surprises).  See init.lua bootstrap for package.path.

-- Number & UI
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.mouse = "a"
vim.opt.clipboard = "unnamedplus"
vim.opt.termguicolors = true
-- vim.opt.guifont = "" -- unset; terminal font wins

-- Window split behaviour
vim.opt.splitbelow = true
vim.opt.splitright = true

-- Search behaviour
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.incsearch = true
vim.opt.hlsearch = true

-- Completion & popup
vim.opt.completeopt = "menuone,noselect"
vim.opt.pumheight = 10 

-- Scroll offsets
vim.opt.scrolloff = 8
vim.opt.sidescrolloff = 8
vim.opt.laststatus = 3
vim.opt.showmode = false
vim.opt.signcolumn = "yes"
vim.opt.wrap = false -- C/Python programmers want no wrap
vim.opt.linebreak = true
vim.opt.spell = false

-- Undo / persistent undo
vim.opt.updatetime = 250
vim.opt.timeoutlen = 400
vim.opt.hidden = true
vim.opt.confirm = true
vim.opt.wildmenu = true
vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.opt.autoindent = true
vim.opt.smartindent = true
vim.opt.fileencoding = "utf-8"
vim.opt.undofile = true
vim.opt.undolevels = 9999
vim.opt.backup = false
vim.opt.swapfile = false
vim.opt.writebackup = false

-- Backspace behaviour
vim.opt.backspace = "indent,eol,start"

-- Line numbering & signcolumn
vim.opt.colorcolumn = "100"
vim.opt.list = true
vim.opt.listchars = "trail:·,nbsp:×"

-- Folding is OFF by default: it constantly moves code out of view while reading
-- C and Python. The old `nvim_treesitter#foldexpr()` no longer exists in the
-- post-rewrite nvim-treesitter, so folding stays off; use indent folding if
-- ever needed (vim.opt.foldmethod = "indent").

-- Diff
vim.opt.diffopt = "filler"

-- Session
vim.opt.sessionoptions = "buffers,curdir,folds,tabpages,windows"

-- Messaging & display
vim.opt.shortmess = "aoOtTlL"
vim.opt.ruler = true
vim.opt.title = true
vim.opt.backupcopy = "yes"

-- Format options (sane defaults)
vim.opt.formatoptions = "jcroql"

-- errorbells
vim.opt.errorbells = true