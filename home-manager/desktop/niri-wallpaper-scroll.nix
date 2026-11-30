{ pkgs, ... }:
{
  home.packages = [ pkgs.niri-wallpaper-scroll ];

  # Vertical wallpaper pan on workspace change: one mpvpaper surface per
  # output (layer `bottom`, above Noctalia's own wallpaper) showing the image
  # Noctalia selected, panned through mpv IPC by workspace idx. Replaces the
  # per-workspace image swapper (niri-wallpaper-watcher), which rewrote
  # Noctalia's settings.toml and reloaded the shell on every switch.
  # Bound to the graphical session (needs NIRI_SOCKET + Noctalia running).
  systemd.user.services.niri-wallpaper-scroll = {
    Unit = {
      Description = "Vertical wallpaper pan on niri workspace change";
      After = [
        "graphical-session.target"
        "noctalia.service"
      ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      # The first image comes from `noctalia msg wallpaper-get`; wait for it.
      ExecStartPre = "${pkgs.bash}/bin/bash -c 'until ${pkgs.noctalia}/bin/noctalia msg wallpaper-get >/dev/null 2>&1; do sleep 1; done'";
      ExecStart = "${pkgs.niri-wallpaper-scroll}/bin/niri-wallpaper-scroll";
      Environment = [
        "NWS_ZOOM=0.35"
        "NWS_STEPS=6"
        "NWS_DURATION_MS=120"
      ];
      Nice = 10;
      IOSchedulingClass = "idle";
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
