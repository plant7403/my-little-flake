-- Treesitter for C and Python.
--
-- This targets the POST-REWRITE nvim-treesitter API (0.10.x, the master branch
-- nixpkgs ships). The old `nvim-treesitter.configs` module and its
-- `highlight`/`indent`/`ensure_installed` config keys no longer exist — the old
-- `require("nvim-treesitter.configs").setup{...}` call therefore failed inside a
-- pcall and silently left highlighting OFF.
--
-- What changed in the rewrite, and why this file is so short:
--   * Highlighting is native now via `vim.treesitter.start()`, which this file
--     calls explicitly per buffer (nothing auto-starts it — not Neovim core,
--     not this plugin's `plugin/*.lua`). There is no highlight toggle left.
--   * Indentation is opt-in per buffer via `indentexpr`, which this plugin still
--     exposes; that is the other thing wired up below.
--   * There is no `ensure_installed` — parsers are closed over by nixpkgs, which is
--     the point of the size budget (a store parser is shared by every project
--     instead of being compiled into a per-machine data dir on first run).
--
-- Deliberately NO install/compile path: nothing here may reach the network or a C
-- compiler. A parser missing from the Nix closure must degrade to plain syntax
-- highlighting, never download.

local parsers_ready = vim.treesitter.highlighter and vim.treesitter.start ~= nil

-- Only enable treesitter indentation where a parser is actually available:
-- setting indentexpr without a parser yields no indentation at all, and for a
-- language like Markdown that is not in the closure it can look worse than none.
local indent_langs = { c = true, cpp = true, python = true }

if parsers_ready then
  vim.api.nvim_create_augroup("nvimcfg_treesitter", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = "nvimcfg_treesitter",
    pattern = { "c", "cpp", "python" },
    desc = "enable treesitter highlight and indentation",
    callback = function(args)
      -- Start native highlighting explicitly: neither Neovim core nor the
      -- plugin auto-starts it, so without this C/Python buffers get no
      -- treesitter colours at all. pcall keeps a missing parser degrading
      -- to plain syntax instead of erroring.
      pcall(vim.treesitter.start, args.buf)
      local lang = args.match and args.match:match("^%a+")
      local filetype_lang = ({ c = "c", cpp = "cpp", python = "python" })[vim.bo[args.buf].filetype or ""]
      if not (indent_langs[filetype_lang or lang or ""]) then
        return
      end
      -- Respect a filetype that already chose its own indent (e.g. makefiles).
      if vim.bo[args.buf].indentexpr ~= "" then
        return
      end
      vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end,
  })
end