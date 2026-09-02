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
      enable = lib.mkEnableOption "neovim configuration (nvf-based)";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = with pkgs; [
      pkgs.gram
    ];

    # nvf (notashelf/nvf) configuration — currently disabled, kept as reference.
    # Uncomment and configure when ready to activate nvf:
    #
    # imports = [ inputs.nvf.homeManagerModules.default ];
    # programs.nvf = {
    #   enable = true;
    #   settings = {
    #     vim.viAlias = false;
    #     vim.vimAlias = true;
    #
    #     vim.treesitter = {
    #       addDefaultGrammars = true;
    #       context.enable = true;
    #       enable = true;
    #       fold = false;
    #       highlight.enable = true;
    #       indent.enable = true;
    #       textobjects.enable = true;
    #     };
    #     vim.autocomplete.blink-cmp = {
    #       enable = true;
    #       friendly-snippets.enable = true;
    #     };
    #     vim.utility.snacks-nvim.enable = true;
    #     vim.utility.smart-splits.enable = true;
    #     vim.binds.whichKey.enable = true;
    #
    #     vim.lsp = {
    #       enable = true;
    #       formatOnSave = true;
    #       inlayHints.enable = true;
    #       lightbulb.enable = true;
    #       lspconfig.enable = true;
    #       null-ls.enable = true;
    #       nvim-docs-view.enable = true;
    #       otter-nvim.enable = true;
    #       presets.basedpyright.enable = true;
    #     };
    #     vim.languages = {
    #       enableFormat = true;
    #       enableTreesitter = true;
    #       nix = {
    #         enable = true;
    #         extraDiagnostics.enable = true;
    #       };
    #     };
    #     vim.dashboard.dashboard-nvim.enable = true;
    #   };
    # };
    # stylix.targets.nvf.transparentBackground = true;
  };
}
