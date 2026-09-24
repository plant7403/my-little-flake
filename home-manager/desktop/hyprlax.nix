{ pkgs, ... }:
{
  home.packages = [ pkgs.hyprlax ];

  # Parallax wallpaper daemon. Niri support is experimental upstream, so no
  # `-C` flag (it only accepts hyprland/sway/generic/auto) — rely on
  # auto-detect. Shift 150px/workspace, 1s expo slide. The image must be
  # wider than the viewport for the pan to be visible.
  systemd.user.services.hyprlax = {
    Unit = {
      Description = "hyprlax parallax wallpaper (niri)";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.hyprlax}/bin/hyprlax -s 150 -d 1.0 /home/inti/Pictures/Wallpapers/wallhaven-vpddj5.jpg";
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
