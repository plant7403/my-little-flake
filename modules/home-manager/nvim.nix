{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.modules.nvim;
in
{
  options = {
    modules.nvim = {
      enable = lib.mkEnableOption "neovim configuration";
    };
  };

  config = lib.mkIf cfg.enable {
    # --- Why hand-rolled `programs.nvim` + Lua instead of nvf ---
    # nvf pulls a large module graph into the build/store and its binding
    # defaults are deliberately unusual, which conflicts with the "normal/human
    # workflow" requirement. This lightweight setup uses native vim.lsp.enable
    # and minimal nixpkgs attrs only.
    home.packages = with pkgs; [
      pkgs.gram
      pkgs.plenary.nvim
      pkgs.telescope.nvim
      pkgs.nvim-tree-lua
      pkgs.gitsigns.nvim
      pkgs.which-key.nvim
      pkgs.comment.nvim
      pkgs.bufferline.nvim
      pkgs.lualine.nvim
      pkgs.nvim-catppuccin
      pkgs.nvim-treesitter
    ];

    programs.nvim = {
      enable = true;
      package = pkgs.neovim;
      viAlias = true;
      vimAlias = true;
      defaultEditor = true;
    };

    programs.nvim.extraPackages = pkgs.vim-treesitter.withPlugins (ps: [
      ps.c
      ps.python
      ps.vim
    ]);

    # Ship the Lua config directory with exactly this:
    xdg.configFile."nvim" = {
      source = ./nvim;
      recursive = true;
    };

    # Neovim native LSP — clangd for C, ruff-lsp for Python.
    # Requires neovim ≥ 0.11 (nixpkgs 2026 unstable provides 0.12+).
    # No lspconfig/null-ls; native vim.lsp.enable only.
    vim.lsp = {
      enable = true;
      clangd = {
        enable = true;
        cmd = [ "${pkgs.clangd}/bin/clangd" ];
      };
      ruff_lsp = {
        enable = true;
        cmd = [ "${pkgs.ruff_lsp}/bin/ruff-lsp" ];
      };
    };

    # Treesitter — only the parsers we need; no unnecessary builds.
    # Parsers are supplied by Lane C via vim-treesitter.withPlugins (no runtime download).
    vim.treesitter = {
      enable = true;
      ensure_installed = [
        "c"
        "python"
        "nix"
        "vim"
        "vimdoc"
        "markdown"
      ];
    };

    # Human-friendly keymaps are configured in Lua (Lane B init.lua).
    # Here we only enable which-key discoverability.
    vim.binds = {
      which_key = {
        enable = true;
      };
    };
  };
}
