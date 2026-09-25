{ pkgs, ... }:
{
  home.packages = [ pkgs.niri-wallpaper-watcher ];

  # Per-workspace wallpapers (my-little-flake-iafd): subscribes to
  # `niri msg --json event-stream`; on workspace activation sets the
  # wallpaper on the activating output via `noctalia msg wallpaper-set`.
  # Workspace idx maps to Noctalia favorites with wrap-around; sets are
  # skipped when unchanged (tracked per output, seeded from live state so a
  # bare service start changes nothing) with settle-on-last debounce.
  # Bound to the graphical session (needs NIRI_SOCKET + Noctalia running).
  systemd.user.services.niri-wallpaper-watcher = {
    Unit = {
      Description = "Per-workspace wallpaper watcher (niri -> Noctalia)";
      After = [
        "graphical-session.target"
        "noctalia.service"
      ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.niri-wallpaper-watcher}/bin/niri-wallpaper-watcher";
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
