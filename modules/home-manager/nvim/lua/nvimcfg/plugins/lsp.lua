-- Native Neovim 0.12 LSP: server wiring + every buffer-local LSP mapping (C1).
--
-- This repo runs Neovim 0.12.5, so `vim.lsp.config` / `vim.lsp.enable` /
-- `vim.lsp.buf.*` are all core. There is deliberately no nvim-lspconfig, no
-- null-ls and no none-ls anywhere in this config (C8): nvim-lspconfig on 0.12
-- is a shim over the same native API, and the format/lint half of null-ls is
-- what plugins/conform.lua does natively.
--
-- C1 KEY OWNERSHIP, and the fix for D13: this file owns EVERY LSP mapping, and
-- every one of them is bound buffer-local in LspAttach. They therefore exist
-- only in a buffer that actually has a language server, which is what makes the
-- guards below meaningful. nvimcfg.keymaps used to bind <F2>, <F12>, <S-F12>
-- and <A-F12> as GLOBAL mappings that called `vim.lsp.buf.*` unconditionally.
--
-- Measured on 0.12.5 with zero attached clients, so the comment is not
-- speculative: those calls do NOT raise -- they print an ERROR-level message
-- (`[LSP] Rename, no matching language servers with rename capability.`,
-- `[LSP] Format request failed, no matching language servers.`) through
-- vim.notify. That error toast in a plain text buffer is the whole of D13: not a
-- crash, a spurious error on a keypress that cannot possibly mean anything
-- there. The guards below check for a client first and say so at INFO level
-- instead.
--
-- The mapping set, and who owns the rest of the LSP keys:
--   <leader>la  code action         <leader>lf  format buffer
--   <leader>ll  document symbols    <leader>lr  rename symbol
--   <leader>lR  format range        <F2>  rename      <F12>  definition
--   <S-F12>     references          <A-F12> definition (see note)
--   <C-S-f>     format buffer (kitty protocol only, see note)
--
-- `K` is deliberately NOT mapped: vim's default is already hover, and it works
-- for LSP and non-LSP buffers alike, so remapping it could only break things.
-- Global-but-guarded `gd` / `gr` / `gri` / `gI` stay in keymaps.lua (C1) -- that
-- is also the non-F-key twin for <F12>/<S-F12>, so neither key is a dead one.
--
-- <leader>lR instead of <leader>ld for format range: `<leader>ld` is the
-- diagnostic-float key in the current keymaps.lua, and SPEC section 5 lists
-- `<leader>dd` for the diagnostic float while also listing `<leader>ld` for
-- format range. Rather than guess which one S2 deletes, this file uses an
-- unused `<leader>l*` lhs. Uppercase R also follows the config's own convention
-- (gitsigns: <leader>gr = hunk, <leader>gR = buffer) -- lower = narrow scope.

local function has_client(bufnr)
  return #vim.lsp.get_clients({ bufnr = bufnr }) > 0
end

---Bind one buffer-local LSP mapping, refusing to fire without a client.
---@param bufnr integer the buffer the mapping is local to
---@param lhs string
---@param what string human-readable action name; becomes the desc and the notify text
---@param fn fun() the action
local function lsp_map(bufnr, lhs, what, fn)
  vim.keymap.set("n", lhs, function()
    -- Checked on every press, not once at attach time: a client can fail to
    -- start or be shut down while the buffer is still open, and the mapping
    -- outlives it.
    if not has_client(bufnr) then
      vim.notify("[lsp] " .. what .. ": no language server attached to this buffer", vim.log.levels.INFO)
      return
    end
    local ok, err = pcall(fn)
    if not ok then
      -- Keeps a server-side failure (e.g. rename rejected) from leaving an
      -- unhandled error inside a normal-mode mapping.
      vim.notify("[lsp] " .. what .. ": " .. tostring(err), vim.log.levels.WARN)
    end
  end, { buffer = bufnr, desc = what, silent = true })
end

---Format through the one bridge this config has (C5).
---
--- Deliberately NOT guarded on a language client, unlike the mappings above:
--- plugins/conform.lua runs clang-format / ruff as plain binaries, so
--- <leader>lf and <leader>lR must keep working in a C or Python buffer whose
--- server failed to start. Formatting and LSP are independent here on purpose.
local function conform_format(opts)
  local ok, bridge = pcall(require, "nvimcfg.plugins.conform")
  if not ok then
    vim.notify("[lsp] the formatter bridge (plugins/conform.lua) is unavailable", vim.log.levels.INFO)
    return
  end
  bridge.format(opts)
end

-- clangd for C. Note `filetypes` so it never attaches to a Python or Lua buffer:
-- clangd would run on every file it was enabled for and report junk diagnostics.
-- No `-std=` is forced: a C programmer's own flags must not be overridden.
vim.lsp.config("clangd", {
  cmd = { "clangd" },
  filetypes = { "c", "objc", "cpp", "objcpp" },
  clangd_offsets_are_offsets = false,
})

-- ruff for Python: LSP server, linter and formatter in one small Rust binary.
-- Scoped to python filetypes for the same reason as clangd.
vim.lsp.config("ruff", {
  cmd = { "ruff", "server" },
  filetypes = { "python" },
})

vim.lsp.enable({ "clangd", "ruff" })

-- One LspAttach handler for the whole buffer-local layer: the mappings above and
-- the inlay hints. Both are per-buffer facts, so both belong on one event.
local augroup = vim.api.nvim_create_augroup("nvimcfg_lsp", { clear = true })

vim.api.nvim_create_autocmd("LspAttach", {
  group = augroup,
  desc = "bind buffer-local LSP mappings and enable inlay hints",
  callback = function(args)
    local bufnr = args.buf

    lsp_map(bufnr, "<leader>la", "Code action", vim.lsp.buf.code_action)
    lsp_map(bufnr, "<leader>ll", "Document symbols", vim.lsp.buf.document_symbol)

    -- Rename has no meaning without a server (the server owns the workspace
    -- edits), so both rename keys go through the guard. This is the D13 case:
    -- a plain text buffer must not produce an error toast for <F2>.
    lsp_map(bufnr, "<leader>lr", "Rename symbol", vim.lsp.buf.rename)
    lsp_map(bufnr, "<F2>", "Rename symbol (F2)", vim.lsp.buf.rename)

    lsp_map(bufnr, "<F12>", "Go to definition (F12)", vim.lsp.buf.definition)
    lsp_map(bufnr, "<S-F12>", "Go to references (Shift+F12)", vim.lsp.buf.references)

    -- <A-F12> is the VS Code "peek definition" spelling. There is no peek API to
    -- bind: on 0.12.5 both `vim.lsp.buf.peek_definition` and
    -- `vim.lsp.util.peek_definition` are nil (measured), so binding either name
    -- would leave a mapping that throws "attempt to call a nil value" on the
    -- press. This is plain jump-to-definition, which is also what <A-F12> did
    -- before. It is also NOT delivered by Ghostty, which has no kitty keyboard
    -- protocol and so cannot produce Alt+F12 at all -- it is here for a
    -- protocol-capable terminal, and <F12> / `gd` are the reliable spellings.
    lsp_map(bufnr, "<A-F12>", "Go to definition (Alt+F12, needs kitty protocol)", vim.lsp.buf.definition)

    -- Format buffer. Routes through plugins/conform.lua, never require("conform")
    -- directly (C5) -- that direct require in keymaps.lua was D3, a no-op key
    -- because conform was never on the runtimepath.
    vim.keymap.set("n", "<leader>lf", function()
      conform_format()
    end, { buffer = bufnr, desc = "Format buffer", silent = true })

    -- Format RANGE, i.e. the line under the cursor, through conform's `range`
    -- option so the formatter's own range_args path is used (clang-format
    -- --offset/--length, ruff --range) instead of rewriting the whole file.
    --
    -- Normal mode only, and that is a deliberate choice rather than an omission:
    -- a visual-mode "format selection" needs byte-column arithmetic on both ends
    -- of the selection, and conform's range columns are 0-based inclusive while
    -- getpos() returns 1-based -- exactly the kind of off-by-one that formats one
    -- character too few and is not worth guessing at.
    vim.keymap.set("n", "<leader>lR", function()
      local row = vim.api.nvim_win_get_cursor(0)[1]
      local line = vim.api.nvim_buf_get_lines(bufnr, row - 1, row, false)[1] or ""
      conform_format({ range = { start = { row, 0 }, ["end"] = { row, #line } } })
    end, { buffer = bufnr, desc = "Format range (current line)", silent = true })

    -- <C-S-f>: the VS Code format-document spelling, kept only because it
    -- shadows nothing. NOT delivered by Ghostty -- there is no escape sequence
    -- for Ctrl+Shift+F without the kitty keyboard protocol, and Ghostty never
    -- sets KITTY_WINDOW_ID, so on this terminal it is a dead key. <leader>lf is
    -- the one Ghostty-reliable primary.
    vim.keymap.set("n", "<C-S-f>", function()
      conform_format()
    end, { buffer = bufnr, desc = "Format buffer (Ctrl+Shift+F, needs kitty protocol)", silent = true })

    -- Inlay hints, unless the escape hatch is set. Read on EVERY attach rather
    -- than once at startup, so `:lua vim.g.nvim_disable_inlay_hints = true` can
    -- still turn them off for the rest of the session -- which is when you
    -- actually want the switch, not before you have even opened a file.
    if not vim.g.nvim_disable_inlay_hints then
      pcall(vim.lsp.inlay_hint.enable, true, { bufnr = bufnr })
    end
  end,
})