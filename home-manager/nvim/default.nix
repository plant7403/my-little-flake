{ inputs, pkgs, ... }:
{
  imports = [ inputs.nvf.homeManagerModules.default ];
  home.packages = [
    pkgs.alejandra
    pkgs.tree-sitter

    #pkgs.tree-sitter-grammars.tree-sitter-python
    #pkgs.tree-sitter-grammars.tree-sitter-c

  ];
  programs.nvf = {
    enable = true;
    # your settings need to go into the settings attribute set
    # most settings are documented in the appendix
    settings = {
      vim.viAlias = false;
      vim.vimAlias = true;

      vim.treesitter = {
        addDefaultGrammars = true;
        context.enable = true;
        enable = true;
        fold = false;
        highlight = {
          enable = true;
        };
        indent.enable = true;
        textobjects.enable = true;

      };
      vim.autocomplete.blink-cmp = {
        enable = true;
        friendly-snippets.enable = true;
      };
      vim.utility.snacks-nvim.enable = true;
      vim.utility.smart-splits.enable = true;
      vim.binds.whichKey.enable = true;

      vim.lsp = {
        enable = true;
        formatOnSave = true;
        inlayHints.enable = true;
        lightbulb.enable = true;
        lspconfig.enable = true;
        null-ls.enable = true;
        nvim-docs-view.enable = true;
        otter-nvim.enable = true;
        presets = {
          basedpyright.enable = true;

        };
      };
      vim.languages = {
        enableFormat = true;
        enableTreesitter = true;
        nix = {
          enable = true;
          extraDiagnostics = {
            enable = true;

          };
          /*
            format = {

            };
          */
        };
      };

      vim.dashboard.dashboard-nvim.enable = true;

    };
    # vim.extraPlugins = { };
    # lazy.plugins = {
    #
    # };
  };
  # stylix.targets.nvf.transparentBackground = true;

}
