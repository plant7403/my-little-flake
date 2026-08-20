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
  targets.genericLinux.nixGL.vulkan.enable = true;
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
  # };
  programs.zed-editor = {
    enable = true;
    extensions = [
      "nix"
      "python"
      "C"
      "toml"
      # "rust"
    ];
    userSettings = {
      "profiles" = {
        "Blue" = {
          "base" = "user";
          "settings" = {
            "experimental.theme_overrides" = {
              "background" = "#0000ff0f";
              "title_bar.background" = "#0000ff30";
            };
          };
        };
        "Green" = {
          "base" = "user";
          "settings" = {
            "experimental.theme_overrides" = {
              "background" = "#00ff000f";
              "title_bar.background" = "#00ff0030";
            };
          };
        };
        "Red" = {
          "base" = "user";
          "settings" = {
            "experimental.theme_overrides" = {
              "background" = "#ff00000f";
              "title_bar.background" = "#ff000030";
            };
          };
        };
      };
      "preview_tabs" = {
        "enabled" = true;
        "enable_preview_from_project_panel" = true;
        "enable_preview_from_file_finder" = true;
        "enable_preview_from_multibuffer" = true;
        "enable_preview_multibuffer_from_code_navigation" = true;
        "enable_preview_file_from_code_navigation" = true;
        "enable_keep_preview_on_code_navigation" = true;
      };
      # "theme" = {
      #   "mode" = "dark";
      #   "light" = "Base16 vice";
      #   "dark" = "Base16 vice";
      # };
      "terminal" = {
        "shell" = "system";
      };
      "ssh_connections" = [
        {
          "host" = "git.disroot.org";
          "args" = [ ];
          "projects" = [ ];
        }
      ];
      "auto_update" = false;
      "restore_on_startup" = "last_workspace";
      "redact_private_values" = true;
      "accessible_mode" = false;
      "cli_default_open_behavior" = "existing_window";
      "project_panel" = {
        "dock" = "right";
      };
      "disable_ai" = true;
      "code_lens" = "on";
      "inlay_hints" = {
        "show_background" = true;
        "enabled" = true;
      };
      "load_direnv" = "shell_hook";
      "current_line_highlight" = "all";
      "diagnostics_max_severity" = "all";
      "gutter" = {
        "line_numbers" = true;
        "runnables" = true;
        "breakpoints" = true;
        "folds" = true;
        "min_line_number_digits" = 4;
      };
      "tabs" = {
        "close_position" = "right";
        "file_icons" = true;
        "git_status" = true;
        "activate_on_close" = "history";
        "show_close_button" = "hover";
        "show_diagnostics" = "all";
      };
      "session" = {
        "restore_unsaved_buffers" = true;
        "trust_all_worktrees" = true;
      };
      "extend_comment_on_newline" = false;
      "format_on_save" = "modifications_if_available";
      "status_bar" = {
        "experimental.show" = true;
      };
      "toolbar" = {
        "code_actions" = true;
      };
      "show_signature_help_after_edits" = true;
      "auto_signature_help" = true;
      "which_key" = {
        "enabled" = true;
      };
      "autosave" = "on_focus_change";
      "base_keymap" = "VSCode";
      "helix_mode" = false;
      "telemetry" = {
        "diagnostics" = false;
        "metrics" = false;
        "anthropic_retention" = false;
      };
      "icon_theme" = {
        "mode" = "dark";
        "light" = "Colored Zed Icons Theme Light";
        "dark" = "Colored Zed Icons Theme Dark";
      };
      "auto_install_extensions" = {
        "C" = true;
        "nix" = true;
        "python" = true;
        "toml" = true;
      };
      # "buffer_font_family" = "SauceCodePro Nerd Font";
      "buffer_font_size" = 16.0;
      # "ui_font_family" = "SauceCodePro Nerd Font";
      "ui_font_size" = 16.0;
      "vim_mode" = false;
      "lsp" = {
        "nixd" = {
          "settings" = {
            "diagnostic" = {
              "suppress" = [
                "sema-extra-with"
              ];
            };
          };
          "initialization_options" = {
            "formatting" = {
              "command" = [
                "nixfmt"
                "--"
              ];
            };
          };
        };
        "json-language-server" = {
          "settings" = {
            "json" = {
              "keyOrdering" = true;
            };
          };
        };
        "yaml-language-server" = {
          "settings" = {
            "yaml" = {
              "keyOrdering" = true;
            };
          };
        };
      };
      "diagnostics" = {
        "button" = true;
        "include_warnings" = true;
        "inline" = {
          "enabled" = true;
          "update_debounce_ms" = 550;
          "padding" = 4;
          "min_column" = 40;
          "max_severity" = "all";
        };
      };
      "git" = {
        "git_gutter" = "tracked_files";
        "inline_blame" = {
          "enabled" = true;
          "location" = "inline";
          "show_commit_summary" = true;
          "min_column" = 65;
          "padding" = 4;
        };
        "branch_picker" = {
          "show_author_name" = true;
        };
      };
      "languages" = {
        "C" = {
          "format_on_save" = "off";
          "preferred_line_length" = 64;
          "soft_wrap" = "bounded";
        };
        "JSON" = {
          "tab_size" = 4;
        };
      };
      "max_tabs" = 3;
      "middle_click_paste" = false;
      "journal" = {
        "path" = "~";
        "hour_format" = "hour12";
      };
      "jsx_tag_auto_close" = {
        "enabled" = true;
      };
      "debugger" = { };
      "bottom_dock_layout" = "contained";
      "semantic_tokens" = "combined";
      "global_lsp_settings" = {
        "semantic_token_rules" = [
          {
            "token_type" = "zed-highlight-0";
            "foreground_color" = "#F5B041";
            "background_color" = "#F5B04150";
          }
          {
            "token_type" = "zed-highlight-1";
            "foreground_color" = "#85C1E9";
            "background_color" = "#85C1E950";
          }
          {
            "token_type" = "zed-highlight-2";
            "foreground_color" = "#CD6155";
            "background_color" = "#CD615550";
          }
          {
            "token_type" = "zed-highlight-3";
            "foreground_color" = "#AF7AC5";
            "background_color" = "#AF7AC550";
          }
          {
            "token_type" = "zed-highlight-4";
            "foreground_color" = "#48C9B0";
            "background_color" = "#48C9B050";
          }
          {
            "token_type" = "zed-highlight-5";
            "foreground_color" = "#F4D03F";
            "background_color" = "#F4D03F50";
          }
          {
            "token_type" = "zed-highlight-6";
            "foreground_color" = "#52BE80";
            "background_color" = "#52BE8050";
          }
          {
            "token_type" = "zed-highlight-7";
            "foreground_color" = "#FF9933";
            "background_color" = "#FF993350";
          }
        ];
      };
      "experimental.theme_overrides" = {
        "background" = "#00000000";
        "border" = "#00000010";
        "border.variant" = "#00000010";
        "element.background" = "#00000000";
        "element.hover" = "#00000020";
        "element.selection_background" = "#00000000";
        "editor.active_line.background" = "#3f3f4660";
        "editor.active_line_number" = "#ffffffcc";
        "editor.background" = "#0000001f";
        "editor.gutter.background" = "#0000003f";
        "editor.indent_guide" = "#9999ff65";
        "editor.indent_guide_active" = "#bbbbffc5";
        "editor.line_number" = "#ffffff40";
        "elevated_surface.background" = "#222222ee";
        "panel.background" = "#00000030";
        "panel.overlay_background" = "#00000055";
        "panel.indent_guide" = "#99999940";
        "panel.indent_guide_active" = "#999999e0";
        "panel.indent_guide_hover" = "#aaaaaaf0";
        "scrollbar.thumb.background" = "#52525bc0";
        "scrollbar.track.background" = "#52525ba0";
        "status_bar.background" = "#00000070";
        "surface.background" = "#ffffffff";
        "tab.active_background" = "#44559950";
        "tab.inactive_background" = "#00000011";
        "tab_bar.background" = "#00000030";
        "terminal.background" = "#00000040";
        "terminal.foreground" = "#22269cff";
        "title_bar.background" = "#00090b60";
        "toolbar.background" = "#00000030";
        "background.appearance" = "opaque";
      };
    };
  };

}
