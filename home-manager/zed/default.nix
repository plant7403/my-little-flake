{ pkgs, ... }:

{
  # Code theme is owned by stylix (metheme scheme, see modules/nixos/stylix.nix),
  # which sets userSettings.theme declaratively. Only the transparency layer
  # stays manual below via experimental.theme_overrides — same pattern as
  # ghostty in home-manager/desktop/ghostty.nix.
  # gw1: text-bearing surfaces (editor, gutter, surface) are translucent
  # metheme base00/base01 at high alpha (e6 ~= 90%) — solid enough that
  # blurred wallpaper never bleeds glyphs, sheer enough for a coherent
  # transparent layout. Chrome keeps its translucency.
  stylix.targets.zed.enable = true;

  home.packages = with pkgs; [
    alejandra
    tree-sitter
  ];

  programs.zed-editor = {
    enable = true;
    extensions = [
      "nix"
      "python"
      "C"
      "toml"
      # "rust"
      # 05f: provides "Colored Zed Icons Theme Dark/Light" (icon_theme below);
      # missing extension caused 140 "icon theme not found" errors in Zed.log
      "colored-zed-icons-theme"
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
      "terminal" = {
        "shell" = "system";
      };
      "ssh_connections" = [
        {
          "args" = [ ];
          "host" = "git.disroot.org";
          "projects" = [ ];
        }
      ];
      "jupyter" = {
        "kernel_selections" = { };
      };
      "auto_update" = false;
      "restore_on_startup" = "last_workspace";
      "redact_private_values" = true;
      "accessible_mode" = false;
      "cli_default_open_behavior" = "existing_window";
      "project_panel" = {
        "dock" = "right";
      };
      "disable_ai" = false;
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
        "bookmarks" = false;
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
      "always_treat_brackets_as_autoclosed" = true;
      "linked_edits" = true;
      "seed_search_query_from_cursor" = "selection";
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
        "colored-zed-icons-theme" = true;
      };
      "buffer_font_family" = "SauceCodePro Nerd Font Mono";
      "buffer_font_size" = 16.0;
      "ui_font_family" = "SauceCodePro Nerd Font Mono";
      "ui_font_size" = 16.0;
      "vim_mode" = false;
      "lsp" = {
        "basedpyright" = {
          "settings" = {
            "basedpyright" = {
              "analysis" = {
                "typeCheckingMode" = "abracadabra";
                "diagnosticMode" = "workspace";
                "exclude" = [
                  ".venv"
                  "**/__pycache__"
                  "build"
                  "dist"
                  "venv"
                  ".direnv"
                ];
                "autoImportCompletions" = true;
                "includeExternalModules" = true;
                "reportUnusedVariable" = false;
                "reportUnusedImport" = false;
                "inlayHints" = {
                  "callArgumentNames" = true;
                  "functionReturnTypes" = true;
                  "variableTypes" = true;
                };
              };
            };
            "basedpyright.analysis" = {
              "diagnosticMode" = "workspace";
              "inlayHints" = {
                "callArgumentNames" = true;
              };
            };
          };
        };
        "ty" = {
          "settings" = {
            "ty.analysis" = {
              "diagnosticMode" = "workspace";
              "inlayHints" = {
                "callArgumentNames" = true;
              };
            };
          };
        };
        "nixd" = {
          "settings" = {
            "nixpkgs" = {
              "expr" = "import <nixpkgs> { }";
            };
            "formatting" = {
              "command" = [
                "nixpkgs-fmt"
              ];
            };
            "options" = {
              "nixos" = {
                "expr" = "(builtins.getFlake \"/home/inti/my-little-flake\").nixosConfigurations.stellar.options";
              };
              "home-manager" = {
                "expr" =
                  "(builtins.getFlake \"/home/inti/my-little-flake\").nixosConfigurations.stellar.options.home-manager.users.type.getSubOptions []";
              };
            };
            "diagnostic" = {
              "suppress" = [
                "sema-extra-with"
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
      "lsp_document_colors" = "background";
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
        "Python" = {
          "code_actions_on_format" = {
            "source.organizeImports.ruff" = true;
          };
        };
        "C" = {
          "format_on_save" = "modifications_if_available";
          "preferred_line_length" = 64;
          "soft_wrap" = "bounded";
        };
        "Nix" = {
          "language_servers" = [
            "nixd"
            "!nil"
          ];
        };
      };
      "middle_click_paste" = false;
      "journal" = {
        "path" = "~";
        "hour_format" = "hour12";
      };
      "jsx_tag_auto_close" = {
        "enabled" = true;
      };
      "dap" = {
        "CodeLLDB" = {
          "binary" =
            "${pkgs.vscode-extensions.vadimcn.vscode-lldb}/share/vscode/extensions/vadimcn.vscode-lldb/adapter/codelldb";
        };
      };
      "debugger" = { };
      "bottom_dock_layout" = "contained";
      "semantic_tokens" = "combined";
      "global_lsp_settings" = {
        "semantic_token_rules" = [
          {
            "background_color" = "#F5B04150";
            "foreground_color" = "#F5B041";
            "token_type" = "zed-highlight-0";
          }
          {
            "background_color" = "#85C1E950";
            "foreground_color" = "#85C1E9";
            "token_type" = "zed-highlight-1";
          }
          {
            "background_color" = "#CD615550";
            "foreground_color" = "#CD6155";
            "token_type" = "zed-highlight-2";
          }
          {
            "background_color" = "#AF7AC550";
            "foreground_color" = "#AF7AC5";
            "token_type" = "zed-highlight-3";
          }
          {
            "background_color" = "#48C9B050";
            "foreground_color" = "#48C9B0";
            "token_type" = "zed-highlight-4";
          }
          {
            "background_color" = "#F4D03F50";
            "foreground_color" = "#F4D03F";
            "token_type" = "zed-highlight-5";
          }
          {
            "background_color" = "#52BE8050";
            "foreground_color" = "#52BE80";
            "token_type" = "zed-highlight-6";
          }
          {
            "background_color" = "#FF993350";
            "foreground_color" = "#FF9933";
            "token_type" = "zed-highlight-7";
          }
        ];
      };
      "experimental.theme_overrides" = {
        "background" = "#00000000";
        "border" = "#00000010";
        "border.variant" = "#00000010";
        "panel.indent_guide" = "#99999940";
        "panel.indent_guide_active" = "#999999e0";
        "panel.indent_guide_hover" = "#aaaaaaf0";
        "element.background" = "#00000000";
        "element.hover" = "#00000020";
        # gw0: explicit stylix element.selected #4c4f5cff. (Was transparent
        # #00000000 = invisible selection. Must stay EXPLICIT: HM merges
        # userSettings into settings.json and never deletes keys, so merely
        # dropping a key leaves the stale live value behind.)
        "element.selection_background" = "#4c4f5cff";
        "editor.active_line.background" = "#3f3f4660";
        "editor.active_line_number" = "#ffffffcc";
        # gw1: translucent metheme base00 #27292ee6 (was opaque #27292eff).
        # e6 (90%) keeps EAF2FF glyphs on a near-solid surface so blurred
        # wallpaper never bleeds through dense code; gutter matches editor
        # for a uniform code surface.
        "editor.background" = "#27292ee6";
        "editor.gutter.background" = "#27292ee6";
        "editor.indent_guide" = "#9999ff65";
        "editor.indent_guide_active" = "#bbbbffc5";
        "editor.line_number" = "#ffffff40";
        # gw1: elevated popovers aligned off-palette #222222ee -> metheme
        # base01 #32363de6 so menus/completions share the surface hue.
        "elevated_surface.background" = "#32363de6";
        # gw1: panel tuned to metheme base00 #27292ed9 (was pure-black wash
        # #00000030 that lost the hue); overlay takes base01 #32363de6 so
        # modals stay solid.
        "panel.background" = "#27292ed9";
        "panel.overlay_background" = "#32363de6";
        "panel.focused_border" = "#00000005";
        "scrollbar.thumb.background" = "#52525bc0";
        "scrollbar.track.background" = "#52525ba0";
        "status_bar.background" = "#00000070";
        # gw1: translucent metheme base01 #32363de6 (was opaque #32363dff).
        # e6 keeps near-white EAF2FF completion/menu text readable. Kept
        # explicit — see merge note above.
        "surface.background" = "#32363de6";
        # gw1: active tab keeps its blue hue at readable alpha (was #44559950);
        # inactive tabs take base00 at the 0x99 readability floor so filenames
        # stay legible while clearly dimmer than the active tab.
        "tab.active_background" = "#445599d9";
        "tab.inactive_background" = "#27292e99";
        "tab_bar.background" = "#00000030";
        # gw1: terminal tuned to metheme base00 #27292ed9 (was pure-black
        # #00000040 wash); EAF2FF foreground pops at 85% with the
        # ghostty-pattern translucency kept.
        "terminal.background" = "#27292ed9";
        # gw0: explicit stylix terminal.foreground #eaf2ffff. (Was dark navy
        # #22269cff on near-black = unreadable. Kept explicit — see merge
        # note above.) Terminal bg stays translucent deliberately
        # (ghostty-pattern aesthetic).
        "terminal.foreground" = "#eaf2ffff";
        "title_bar.background" = "#00090b60";
        "toolbar.background" = "#00000030";
        # lum: window-level compositing must stay transparent so panes/chrome
        # go translucent again. Text surfaces stay readable via their own
        # high alpha (editor/gutter #27292ee6 etc.) — "opaque" here forced
        # the whole window solid and voided the translucent-chrome intent.
        "background.appearance" = "transparent";
      };
    };
  };
}
