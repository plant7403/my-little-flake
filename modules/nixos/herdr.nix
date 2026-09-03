{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.services.herdr;

  # Catppuccin Mocha hex values (matching dotbar in zsh.nix)
  # Only keys verified as valid herdr theme.custom values.
  catppuccin = {
    base = "#1e1e2e"; # panel_bg
    mantle = "#181825"; # sidebar_bg
    mauve = "#cba6f7"; # accent
    blue = "#89b4fa";
    green = "#a6e3a1";
    yellow = "#f9e2af";
    red = "#f38ba8";
  };

  scrollbackLines = 50000;
  # 50k lines * ~200 bytes avg = ~10MB
  scrollbackBytes = scrollbackLines * 200;

  # Build the herdr config.toml declaratively.
  # Keys verified against herdr v0.8.2 docs: https://herdr.dev/docs/configuration/
  # Only documented theme.custom keys: panel_bg, sidebar_bg, accent, green, blue, red, yellow.
  herdrConfig = pkgs.writeText "herdr-config.toml" ''
    onboarding = false

    [theme]
    name = "catppuccin"
    auto_switch = false

    [theme.custom]
    sidebar_bg = "${catppuccin.mantle}"
    panel_bg = "${catppuccin.base}"
    accent = "${catppuccin.mauve}"
    green = "${catppuccin.green}"
    blue = "${catppuccin.blue}"
    yellow = "${catppuccin.yellow}"
    red = "${catppuccin.red}"

    [terminal]
    default_shell = ""
    shell_mode = "auto"
    new_cwd = "follow"

    [session]
    resume_agents_on_restore = true

    [worktrees]
    directory = "~/.herdr/worktrees"

    [ui]
    status_indicators = "dots"
    pane_outer_borders = true
    window_title = "{hostname}: {workspace}"

    [ui.toast]
    delivery = "herdr"

    # Scrollback: 50k lines matching tmux historyLimit
    [advanced]
    scrollback_limit_bytes = ${toString scrollbackBytes}

    # Keybindings: mirror tilish Ctrl+Alt modifier, keep ctrl+alt+p prefix
    [keys]
    prefix = "ctrl+alt+p"

    # Tab / workspace management (tilish-style)
    new_tab = "ctrl+alt+c"
    close_tab = "ctrl+alt+w"
    next_tab = "ctrl+alt+n"
    previous_tab = "ctrl+alt+space"
    rename_tab = "ctrl+alt+r"
    switch_tab = "prefix+1..9"
    new_workspace = "ctrl+alt+s"
    close_workspace = "ctrl+alt+shift+w"
    rename_workspace = "ctrl+alt+shift+r"
    workspace_picker = "ctrl+alt+e"

    # Pane focus (tilish h/j/k/l)
    focus_pane_left = "prefix+h"
    focus_pane_down = "prefix+j"
    focus_pane_up = "prefix+k"
    focus_pane_right = "prefix+l"

    # Pane splits (tilish-style)
    split_vertical = "prefix+\\"
    split_horizontal = "prefix+-"
    close_pane = "prefix+x"

    # Resize mode
    resize_mode = "prefix+z"

    # Sidebar
    toggle_sidebar = "prefix+b"

    # Misc
    goto = "prefix+g"
    detach = "ctrl+alt+d"
    copy_mode = "prefix+["
    edit_scrollback = "prefix+e"
    zoom = "ctrl+alt+f"
    reload_config = "ctrl+alt+r"

    # Notifications: uses existing dbus/mako path via opencode-simple-notify
    [ui.sound]
    enabled = false
  '';
in
{
  options.services.herdr = {
    enable = mkEnableOption "herdr agent multiplexer";
    package = mkOption {
      type = types.package;
      default = pkgs.herdr;
      defaultText = "pkgs.herdr";
      description = "The herdr package to use.";
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    environment.etc."herdr/config.toml".source = herdrConfig;

    systemd.user.services.herdr = {
      description = "Herdr agent multiplexer server";
      after = [ "graphical-session-pre.target" ];
      wants = [ "graphical-session-pre.target" ];
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${cfg.package}/bin/herdr server";
        Restart = "on-failure";
        RestartSec = 3;
      };
      environment = {
        # Point herdr at the declarative config; do NOT override XDG_CONFIG_HOME
        # which would redirect logs/state into /etc.
        HERDR_CONFIG_PATH = "/etc/herdr/config.toml";
      };
    };
  };
}
