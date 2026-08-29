{ pkgs, ... }:

# imports = [ inputs.nvf.homeManagerModules.default ];
# programs.nvf = {
#   enable = true;
#   # your settings need to go into the settings attribute set
#   # most settings are documented in the appendix
#   settings = {
#     vim.viAlias = false;
#     vim.vimAlias = true;

#     vim.treesitter = {
#       addDefaultGrammars = true;
#       context.enable = true;
#       enable = true;
#       fold = false;
#       highlight = {
#         enable = true;
#       };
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

#     vim.lsp = {
#       enable = true;
#       formatOnSave = true;
#       inlayHints.enable = true;
#       lightbulb.enable = true;
#       lspconfig.enable = true;
#       null-ls.enable = true;
#       nvim-docs-view.enable = true;
#       otter-nvim.enable = true;
#       presets = {
#         basedpyright.enable = true;

#       };
#     };
#     vim.languages = {
#       enableFormat = true;
#       enableTreesitter = true;
#       nix = {
#         enable = true;
#         extraDiagnostics = {
#           enable = true;

#         };
#         /*
#           format = {

#           };
#         */
#       };
#     };

#     vim.dashboard.dashboard-nvim.enable = true;

#   };
#   # vim.extraPlugins = { };
#   # lazy.plugins = {
#   #
#   # };
# };
# stylix.targets.nvf.transparentBackground = true;
# targets.genericLinux.nixGL.vulkan.enable = true

# systemd.user.services.polkit-gnome-authentication-agent-1 = {
#   Unit = {
#     Description = "polkit-gnome-authentication-agent-1";
#     Wants = [ "graphical-session.target" ];
#     After = [ "graphical-session.target" ];
#   };
#   Install = {
#     WantedBy = [ "graphical-session.target" ];
#   };
#   Service = {
#     Type = "simple";
#     ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
#     Restart = "on-failure";
#     RestartSec = 1;
#     TimeoutStopSec = 10;
#   };
{
  home.packages = with pkgs; [
    pkgs.gram
  ];
}
