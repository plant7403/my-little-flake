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
-- Each require is guarded so one missing file cannot abort startup.
for _, module in ipairs({
  "nvimcfg.options",
  "nvimcfg.keymaps",
  "nvimcfg.autocmds",
  "nvimcfg.plugins.diagnostics",
  "nvimcfg.plugins.completion",
  "nvimcfg.plugins.telescope",
  "nvimcfg.plugins.treesitter",
  "nvimcfg.plugins.lsp",
  "nvimcfg.plugins.gitsigns",
  "nvimcfg.plugins.filetree",
  "nvimcfg.plugins.ui",
}) do
  pcall(require, module)
end