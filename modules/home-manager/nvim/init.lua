-- Minimal bootstrap. Everything else lives in lua/nvimcfg/.
--
-- The config directory is a nix store symlink, so the module search path is
-- derived from this file's own location instead of stdpath(): stdpath() may
-- resolve through the symlink into a store path that is not on disk.
local source = debug.getinfo(1, "S").source
local root = source:sub(1, 1) == "@" and source:sub(2) or vim.fn.expand("<sfile>:p:h")
root = vim.fs.dirname(vim.fs.normalize(root))

for _, pattern in ipairs({ "lua/?.lua", "lua/?/init.lua" }) do
  local entry = root .. "/" .. pattern
  if not package.path:find(entry, 1, true) then
    package.path = entry .. ";" .. package.path
  end
end

-- Dependency order: built-in behaviour first, then plugins layered on top.
--
-- The second group is in the exact order the plugins are declared in
-- modules/home-manager/nvim.nix `plugins`, because that list is the single source
-- of truth (C2): a module whose plugin is declared later must not be applied
-- earlier, or the plugin's defaults land after something already read them.
-- The trailing comment on each entry names the package it belongs to.
--
-- `plugins/diagnostics`, `plugins/lsp` and `plugins/terminal` sit in the FIRST
-- group even though they live under plugins/: nothing backs them but core APIs
-- (vim.diagnostic, vim.lsp, `:terminal`), so they are behaviour, not plugins.
-- terminal is loaded before keymaps specifically so a mapping can capture
-- `M.toggle()` whether it dereferences it eagerly at load time or lazily inside
-- the rhs, which is the lazy pattern telescope.lua and filetree.lua use.
--
-- Each require is guarded so one missing file cannot abort startup.
for _, module in ipairs({
  -- Built-in behaviour: core options, the mappings that consume everything else,
  -- the autocmds, and the three core-API wrappers.
  "nvimcfg.options",
  "nvimcfg.plugins.terminal", -- core `:terminal`
  "nvimcfg.plugins.diagnostics", -- vim.diagnostic.*
  "nvimcfg.keymaps",
  "nvimcfg.autocmds",
  "nvimcfg.plugins.lsp", -- vim.lsp.config/enable

  -- Declared plugins, in registry order (modules/home-manager/nvim.nix).
  "nvimcfg.plugins.telescope", -- telescope-nvim
  "nvimcfg.plugins.filetree", -- nvim-tree-lua
  "nvimcfg.plugins.gitsigns", -- gitsigns-nvim
  "nvimcfg.plugins.ui", -- which-key / bufferline / lualine / catppuccin
  "nvimcfg.plugins.treesitter", -- nvim-treesitter
  "nvimcfg.plugins.completion", -- nvim-cmp + sources + luasnip
  "nvimcfg.plugins.conform", -- conform-nvim
  "nvimcfg.plugins.autopairs", -- nvim-autopairs
  "nvimcfg.plugins.persistence", -- persistence-nvim
}) do
  pcall(require, module)
end