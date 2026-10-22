-- conform.nvim: the single formatting bridge for this config (C5).
--
-- Everything that formats goes through `M.format()` here:
--   * nvimcfg.keymaps   binds the keys and calls M.format
--   * plugins/lsp.lua   binds the buffer-local keys and calls M.format
--   * autocmds.lua      owns the BufWritePre hook and gates it on
--                       M.format_on_save_enabled()
-- No other file may `require("conform")` directly. That is the whole point of
-- this module: D3 was a `require("conform")` in a keymap for a plugin that was
-- not on the runtimepath, so every format keypress silently did nothing.
--
-- LAZY BY DESIGN, same reasoning as nvimcfg.plugins.telescope and
-- nvimcfg.plugins.filetree: conform is only needed when the user actually asks
-- for a format, and requiring it eagerly costs startup in a config that is
-- measured at 172-202 ms. `M.setup()` therefore runs on the first `M.format()`,
-- not at require time -- and init.lua's `pcall(require, ...)` only builds this
-- table, which is free.

local M = {}

local applied = false

---True when BufWritePre should format.
---
--- DEFAULT OFF, and deliberately so. conform's job here is clang-format (LLVM
--- defaults, 80 columns, 2-space indent) and ruff format (88 columns, 4-space
--- indent). Neither matches this config's C/Python conventions, so an automatic
--- format-on-save would rewrite every file the moment it is saved -- a silent,
--- repo-wide diff produced by the act of editing. Silently reformatting a C file
--- with clang-format's LLVM defaults is exactly the surprise this config exists
--- to remove, so the user opts in explicitly:
---     :lua vim.g.nvimcfg_format_on_save = true
---
--- `vim.g` round-trips Lua booleans as real booleans, so this needs `true`
--- exactly -- `vim.g.nvimcfg_format_on_save = 1` or ="1" does NOT enable it.
--- The kill switch `vim.g.nvimcfg_no_format_on_save = true` wins over it, for
--- the one buffer where formatting must not happen.
---
-- C5 note: autocmds.lua owns the BufWritePre autocmd and calls this. This module
-- must never register a save hook of its own, which is also why conform's own
-- `format_on_save` setup key is deliberately left unset below.
function M.format_on_save_enabled()
  return vim.g.nvimcfg_format_on_save == true and vim.g.nvimcfg_no_format_on_save ~= true
end

---Apply our conform defaults exactly once, on first use.
function M.setup()
  if applied then
    return
  end

  local ok, conform = pcall(require, "conform")
  if not ok then
    -- Absent: stay silent here and let M.format() report it at the keypress,
    -- which is where a user can actually act on the information.
    return
  end

  conform.setup({
    -- Only the filetypes this config actually formats. Both entries are real
    -- formatter modules in the locked nixpkgs conform (9.1.0):
    --   lua/conform/formatters/clang_format.lua
    --   lua/conform/formatters/ruff_format.lua
    --   lua/conform/formatters/ruff_organize_imports.lua
    -- Verified against the store path, not from memory -- a formatter name that
    -- does not exist makes conform print an error and format nothing.
    --
    -- `clang_format` is the UNDERSCORE spelling. Upstream renamed it to
    -- `clang-format` and kept this file as a deprecated alias, so both resolve
    -- today; if a future conform drops the alias this is a one-token rename.
    --
    -- Python gets TWO formatters on purpose: ruff_format rewrites the code and
    -- ruff_organize_imports sorts the imports. Nothing here sets
    -- `stop_after_first`, which defaults to false, so both actually run.
    formatters_by_ft = {
      c = { "clang_format" },
      cpp = { "clang_format" },
      python = { "ruff_format", "ruff_organize_imports" },
    },

    -- Both binaries come from this host's home.packages (clang-tools provides
    -- clang-format, pkgs.ruff provides ruff) -- NOT from any plugin closure, so
    -- they are absent on a machine without those packages. Spelling them out
    -- keeps the external dependency visible in one place, and makes a wrong
    -- binary name fail loudly instead of silently formatting nothing.
    --
    -- The key is `command`, not `binary`: `binary` is not a conform option at
    -- all (conform.JobFormatterConfig has command/args/stdin/cwd/...), so a
    -- `binary = ...` override is silently dropped and only "works" because the
    -- built-in default already happens to be the right binary.
    formatters = {
      clang_format = { command = "clang-format" },
      ruff_format = { command = "ruff" },
      ruff_organize_imports = { command = "ruff" },
    },

    -- A filetype with no configured formatter (markdown, a config file, a
    -- buffer before FileType settles) must be SILENT. conform notifies by
    -- default, which turns every `<leader>lf` in a plain text buffer into an
    -- error toast for something the user did not ask for.
    notify_no_formatters = false,
  })

  applied = true
end

---Format a buffer.
---
---@param opts table|nil passed through to conform.format: `range` for a partial
---format, `async`, `formatters`, `bufnr`, ...
function M.format(opts)
  M.setup()

  local ok, conform = pcall(require, "conform")
  if not ok then
    vim.notify("[nvimcfg] conform.nvim is not on the runtimepath, nothing was formatted", vim.log.levels.INFO)
    return
  end

  -- `lsp_format = "fallback"` is what makes formatting work in a buffer with no
  -- language server attached: conform runs the configured binary first and only
  -- asks the LSP when there is nothing to run. "never" (conform's default) would
  -- leave an unconfigured filetype completely unformatted.
  --
  -- `timeout_ms = 1000` bounds the synchronous wait. The format keys are
  -- buffer-local and run in the foreground, so a formatter that hangs (clangd
  -- spawning compile_commands.json, a huge C file) must not freeze the editor.
  local merged = vim.tbl_deep_extend("force", { timeout_ms = 1000, lsp_format = "fallback" }, opts or {})

  -- pcall: conform raises on a formatter name it cannot resolve, and this is a
  -- keypress handler -- it must never propagate an error into normal mode.
  local ok_format, err = pcall(conform.format, merged)
  if not ok_format then
    vim.notify("[nvimcfg] format failed: " .. tostring(err), vim.log.levels.WARN)
  end
end

return M