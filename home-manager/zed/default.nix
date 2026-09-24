{ pkgs, ... }:

{
  # Code theme is owned by stylix (metheme scheme, see modules/nixos/stylix.nix),
  # which sets userSettings.theme declaratively. Only the transparency layer
  # stays manual below via experimental.theme_overrides — same pattern as
  # ghostty in home-manager/desktop/ghostty.nix.
  # gw5: more transparent + more styled (follow-up to gw4 ladder).
  # Backgrounds drop one step (1a<26<33<40<4d) while accents/borders
  # stay or boost (40-66) so regions read apart. Window #17191e1a
  # deepest; editor #27292e33 anchor; terminal #17191e33 single-layer;
  # panel/element #32363d26 base01 vs editor base00; popovers 40/4d
  # float above; active tab #4c4f5c4d brightest vs inactive #27292e1a;
  # status bar base02 tint; focused border cyan #00eaff66 pops; active
  # line base02 tint #4c4f5c26. Stack lands well below ghostty 0.40
  # effective. Explicit keys (HM merge).
  # userSettings into settings.json and never deletes keys, so dropping a
  # key leaves the stale live value behind.
  stylix.targets.zed.enable = true;

  home.packages = with pkgs; [
    alejandra
    tree-sitter
    # h8d0: system clangd so Zed PATH lookup hits before GitHub
    # download fallback (Zed.log 403 rate-limit, c.rs:413 no cached binary).
    clang-tools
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
      # NOTE: the "profiles" Blue/Green/Red test block was deleted here.
      # HM merge never deletes keys, so the owner must manually clear stale
      # profiles from ~/.config/zed/settings.json post-rebuild.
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
        # gw2: 8 metheme accents in order (bg = same hue + 50 alpha).
        "semantic_token_rules" = [
          {
            "background_color" = "#ff29a850";
            "foreground_color" = "#ff29a8";
            "token_type" = "zed-highlight-0";
          }
          {
            "background_color" = "#85ffe050";
            "foreground_color" = "#85ffe0";
            "token_type" = "zed-highlight-1";
          }
          {
            "background_color" = "#f0ffaa50";
            "foreground_color" = "#f0ffaa";
            "token_type" = "zed-highlight-2";
          }
          {
            "background_color" = "#0badff50";
            "foreground_color" = "#0badff";
            "token_type" = "zed-highlight-3";
          }
          {
            "background_color" = "#8265ff50";
            "foreground_color" = "#8265ff";
            "token_type" = "zed-highlight-4";
          }
          {
            "background_color" = "#00eaff50";
            "foreground_color" = "#00eaff";
            "token_type" = "zed-highlight-5";
          }
          {
            "background_color" = "#00f6d950";
            "foreground_color" = "#00f6d9";
            "token_type" = "zed-highlight-6";
          }
          {
            "background_color" = "#ff3d8150";
            "foreground_color" = "#ff3d81";
            "token_type" = "zed-highlight-7";
          }
        ];
      };
      "experimental.theme_overrides" = {
        "background" = "#17191e1a";
        "border" = "#4c4f5c40";
        "border.variant" = "#4c4f5c40";
        "panel.indent_guide" = "#4c4f5c40";
        "panel.indent_guide_active" = "#b0bccc59";
        "panel.indent_guide_hover" = "#b0bccc40";
        "element.background" = "#32363d26";
        "element.hover" = "#4c4f5c40";
        # gw0: explicit stylix element.selected #4c4f5cff. (Was a transparent
        # pure-black wash = invisible selection. Must stay EXPLICIT: HM merges
        # userSettings into settings.json and never deletes keys, so merely
        # dropping a key leaves the stale live value behind.)
        "element.selection_background" = "#4c4f5cff";
        "editor.active_line.background" = "#4c4f5c26";
        "editor.active_line_number" = "#eaf2ffff";
        # gw5: balanced transparent+styled — backgrounds one step below gw4
        # (chrome 1a/26, text 33), accents boosted (59/66) so regions read
        # apart. HM never deletes keys so every value stays explicit.
        "editor.background" = "#27292e33";
        "editor.gutter.background" = "#27292e33";
        "editor.indent_guide" = "#4c4f5c40";
        "editor.indent_guide_active" = "#b0bccc59";
        "editor.line_number" = "#a89db8ff";
        # gw5: elevated popovers base01 #32363d40 — float above content;
        # text stays solid so menus stay readable.
        "elevated_surface.background" = "#32363d40";
        # gw5: panel base01 #32363d26 vs editor base00 #27292e33 (hue split);
        # overlay #32363d4d floats above.
        "panel.background" = "#32363d26";
        "panel.overlay_background" = "#32363d4d";
        "panel.focused_border" = "#00eaff66";
        "scrollbar.thumb.background" = "#b0bccc40";
        "scrollbar.track.background" = "#27292e14";
        "status_bar.background" = "#4c4f5c26";
        # gw5: surface base01 #32363d40. Kept explicit — see merge note above.
        "surface.background" = "#32363d40";
        # gw5: active tab base02 #4c4f5c4d brightest vs inactive base00
        # #27292e1a — wide gap = styled; both metheme, no off-palette blue.
        "tab.active_background" = "#4c4f5c4d";
        "tab.inactive_background" = "#27292e1a";
        "tab_bar.background" = "#17191e26";
        # gw5: terminal base10 #17191e33 — single layer so it stays airier
        # than the stacked editor; EAF2FF foreground pops solid.
        "terminal.background" = "#17191e33";
        # gw0: explicit stylix terminal.foreground #eaf2ffff. Kept explicit
        # — see merge note above. Terminal bg stays translucent deliberately
        # (ghostty-pattern aesthetic).
        "terminal.foreground" = "#eaf2ffff";
        "title_bar.background" = "#32363d1a";
        "toolbar.background" = "#27292e26";
        # lum: window-level compositing must stay transparent so panes/chrome
        # go translucent again. Text surfaces stay readable via their own
        # higher alpha (editor/gutter #27292e33 etc.) — "opaque" here forced
        # the whole window solid and voided the translucent-chrome intent.
        "background.appearance" = "transparent";
      };
    };
  };
}
