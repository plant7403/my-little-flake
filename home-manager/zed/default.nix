{ config, pkgs, ... }:

{
  # Stylix owns the base16 theme; settings mirror it and only alpha is overridden.
  stylix.targets.zed.enable = true;

  home.packages = with pkgs; [
    alejandra
    tree-sitter
    # h8d0: system clangd so Zed PATH lookup hits before GitHub
    # download fallback (Zed.log 403 rate-limit, c.rs:413 no cached binary).
    clang-tools
  ];
  home.file.".config/zed/omp-acp-rpc.yml".text = ''
    # Role aliases resolve against ~/.omp/agent/config.yml on every launch.
    enabledModels:
      - "@default"
      - "@plan"
      - "@slow"
      - "@commit"
      - "@advisor"
      - "@memory"
      - "@smol"
  '';

  programs.zed-editor = {
    enable = true;
    # Extensions per stack (C profile: C + CodeLLDB via dap below;
    # Python profile: python; shared: nix, toml, icons).
    extensions = [
      "nix"
      "python"
      "C"
      "toml"
      # "rust"
      # 05f: provides "Colored Zed Icons Theme Dark/Light" (icon_theme below);
      # missing extension caused 140 "icon theme not found" errors in Zed.log
      "colored-zed-icons-theme"
      "git-firefly"
      "html"
      "make"
    ];
    userSettings = {
      # Role aliases keep ACP's model list in sync with ~/.omp/agent/config.yml
      # without regenerating a config file on every launch.
      "agent_servers" = {
        "omp-acp" = {
          "type" = "custom";
          "command" = "npx";
          "args" = [
            "-y"
            "omp-acp"
          ];
          "env" = {
            "OMP_ACP_RUNTIME_COMMAND" = "omp";
            # PI_CONFIG_FILES is required by the live omp-acp agent server.
            "PI_CONFIG_FILES" = "${config.home.homeDirectory}/.config/zed/omp-acp-rpc.yml";
            "PATH" = builtins.concatStringsSep ":" [
              "${config.home.homeDirectory}/.nix-profile/bin"
              "${config.home.profileDirectory}/bin"
              "/run/current-system/sw/bin"
              "/run/wrappers/bin"
            ];
          };
        };
      };
      "edit_predictions" = {
        "provider" = "open_ai_compatible_api";
        "open_ai_compatible_api" = {
          "api_url" = "http://127.0.0.1:8000/v1/completions";
          "model" = "mimo-v2.6-flash-free";
          "prompt_format" = "infer";
          "max_output_tokens" = 256;
        };
      };
      "theme" = "Base16 Theme by me";
      "base_keymap" = "VSCode";
      "autosave" = "on_focus_change";
      "format_on_save" = "modifications_if_available";
      "show_completions_on_input" = true;
      "buffer_font_size" = 14.0;
      "ui_font_size" = 14.0;
      "terminal" = {
        "font_size" = 12.0;
        "shell" = "system";
      };
      "preview_tabs" = {
        "enabled" = true;
      };
      "tabs" = {
        "file_icons" = true;
        "git_status" = true;
        "show_diagnostics" = "all";
      };
      "git" = {
        "git_gutter" = "tracked_files";
      };
      "gutter" = {
        "line_numbers" = true;
        "folds" = true;
        "breakpoints" = true;
      };
      "inlay_hints" = {
        "enabled" = true;
      };
      "icon_theme" = {
        "dark" = "Colored Zed Icons Theme Dark";
        "light" = "Colored Zed Icons Theme Light";
        "mode" = "dark";
      };
      "telemetry" = {
        "diagnostics" = false;
        "metrics" = false;
      };
      "redact_private_values" = true;
      "session" = {
        "restore_unsaved_buffers" = true;
      };
      # Alpha-only overrides: RGB stays the current metheme base00/base01/base02
      # from modules/nixos/stylix.nix (keep in sync when the palette changes).
      # Zed needs both the window appearance switch and alpha on the surfaces.
      "experimental.theme_overrides" = {
        "background" = "#17191e1a";
        "background.appearance" = "transparent";
        "editor.background" = "#27292e33";
        "editor.gutter.background" = "#27292e33";
        "element.background" = "#32363d26";
        "panel.background" = "#32363d26";
        "surface.background" = "#32363d40";
        "elevated_surface.background" = "#32363d40";
        "status_bar.background" = "#4c4f5c26";
        "title_bar.background" = "#32363d1a";
        "toolbar.background" = "#27292e26";
        "tab_bar.background" = "#17191e26";
        "tab.inactive_background" = "#27292e1a";
        "tab.active_background" = "#4c4f5c4d";
        "terminal.background" = "#17191e33";
      };
    };
  };
}
