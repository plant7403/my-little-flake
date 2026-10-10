-- Native Neovim 0.12+ LSP configuration. No lspconfig, no null-ls.
-- This repo runs Neovim 0.12.5, so `vim.lsp.config` / `vim.lsp.enable` exist.
if vim.lsp and vim.lsp.config and vim.lsp.enable then

  -- Shared on_attach. `K` is left as vim's default hover on purpose — it is already
  -- the muscle-memory mapping and remapping it would break non-LSP hover too.
  -- The rest of the LSP actions are attached BUFFER-LOCAL so they only exist while
  -- a server is actually attached to that buffer.
  local function on_attach(client, bufnr)
    local opts = { buffer = bufnr }
    vim.keymap.set("n", "<leader>la", vim.lsp.buf.code_action, vim.tbl_extend("force", opts, { desc = "Code action" }))
    vim.keymap.set("n", "<leader>lf", vim.lsp.buf.format, vim.tbl_extend("force", opts, { desc = "Format buffer" }))
    vim.keymap.set("n", "<leader>ll", vim.lsp.buf.document_symbol, vim.tbl_extend("force", opts, { desc = "Document symbols" }))
    vim.keymap.set("n", "<leader>lr", vim.lsp.buf.rename, vim.tbl_extend("force", opts, { desc = "Rename symbol" }))
  end

  -- clangd for C. Note `filetypes` so it never attaches to a Python or Lua buffer:
  -- clangd would run on every file it was enabled for and report junk diagnostics.
  -- No `-std=` is forced: a C programmer's own flags must not be overridden.
  vim.lsp.config("clangd", {
    cmd = { "clangd" },
    filetypes = { "c", "objc", "cpp", "objcpp" },
    clangd_offsets_are_offsets = false,
    on_attach = on_attach,
  })

  -- ruff for Python: LSP server, linter and formatter in one small Rust binary.
  -- Scoped to python filetypes for the same reason as clangd.
  vim.lsp.config("ruff", {
    cmd = { "ruff", "server" },
    filetypes = { "python" },
    on_attach = on_attach,
  })

  vim.lsp.enable({ "clangd", "ruff" })

  -- Inlay hints, off if the user set vim.g.nvim_disable_inlay_hints before startup.
  if not vim.g.nvim_disable_inlay_hints then
    vim.api.nvim_create_augroup("nvimcfg_lsp", { clear = true })
    vim.api.nvim_create_autocmd("LspAttach", {
      group = "nvimcfg_lsp",
      callback = function(args)
        pcall(vim.lsp.inlay_hint.enable, true, { bufnr = args.buf })
      end,
      desc = "enable inlay hints on LSP attach",
    })
  end
end