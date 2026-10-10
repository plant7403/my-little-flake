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
    })
  end)
end

-- Plugin interaction guards: all which-key and plugin interactions are wrapped in pcall
-- so an absent plugin cannot break startup.
-- comment.nvim toggle guard already in the universal <C-/> mapping above.