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
  stylix.targets.nvf.transparentBackground = true;
  #stylix.targets.niri.transparentBackground = true;
  #stylix.targets.noctalia.transparentBackground = true;
  # stylix.targets.zed.transparentBackground = true;
  targets.genericLinux.nixGL.vulkan.enable = true;
  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    Unit = {
      Description = "polkit-gnome-authentication-agent-1";
      Wants = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
      TimeoutStopSec = 10;
    };
  };
  programs.zed-editor = {
    enable = true;
    extensions = [
      "nix"
      "python"
      # "C"
      "toml"
      # "rust"
    ];
    userSettings = {
      # theme = {
      #   mode = "system";
      #   dark = "One Dark";
      #   light = "One Light";
      # };

      "experimental.theme_overrides" = {
        # thanks to nix-converter
        "background.appearance" = "blurred";
        "background" = "#09090bcc";
        "panel.background" = "#00000040";
        "editor.background" = "#00000030";
        "terminal.background" = "#00000030";
        "toolbar.background" = "#00000040";
        "tab_bar.background" = "#00000040";
        "tab.inactive_background" = "#00000020";
        "tab.active_background" = "#3f3f4660";
        "status_bar.background" = "#09090bcc";
        "title_bar.background" = "#09090bcc";
        "border" = "#00000000";
        "border.variant" = "#00000000";
        "scrollbar.track.background" = "#52525b20";
        "scrollbar.thumb.background" = "#52525b40";
        "editor.gutter.background" = "#00000000";
        "editor.active_line.background" = "#3f3f4640";
        "editor.line_number" = "#ffffff70";
        "editor.active_line_number" = "#ffffffcc";
        "editor.indent_guide" = "#ffffff25";
        "editor.indent_guide_active" = "#ffffff70";
        "surface.background" = "#ffffff08";
        "elevated_surface.background" = "#ffffff12";
      };

      hour_format = "hour24";
      vim_mode = false;
    };
  };

}
