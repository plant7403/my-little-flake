# Keybindings are a CLIENT-local setting in herdr 0.9.1. The server config at
# /etc/herdr/config.toml only reaches clients launched from a herdr pane (they
# inherit HERDR_CONFIG_PATH); a client started straight from kitty reads this
# file instead. Keep prefix + tmux-style binds here too, or ctrl+a does nothing.
{ pkgs, ... }:
{
  xdg.configFile."herdr/config.toml".source = pkgs.writeText "herdr-client-config.toml" ''
    onboarding = false

    [ui]
    status_indicators = "dots"

    [ui.toast]
    delivery = "herdr"

    [theme]
    name = "terminal"
    auto_switch = false

    [ui.sound]
    enabled = true

    [keys]
    prefix = "ctrl+a"
    new_tab = "prefix+c"
    close_tab = "prefix+shift+x"
    next_tab = "prefix+n"
    previous_tab = "prefix+p"
    rename_tab = "prefix+comma"
    split_vertical = "prefix+percent"
    split_horizontal = "prefix+quote"
    resize_mode = "prefix+r"
    detach = "prefix+d"
    zoom = "prefix+z"
    focus_pane_left = "prefix+left"
    focus_pane_down = "prefix+down"
    focus_pane_up = "prefix+up"
    focus_pane_right = "prefix+right"
  '';
}
