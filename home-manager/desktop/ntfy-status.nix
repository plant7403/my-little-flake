{ pkgs, ... }:
{
  home.packages = [ pkgs.ntfy ];

  # Subscribe to Pak-Unity status-page ops alerts; ntfy CLI raises native
  # desktop notifications per message. Topic is public (no secret); the push
  # server lives on pak-academy (push.pak.academy). Bound to the graphical
  # session so DBUS notifications have somewhere to go.
  systemd.user.services.ntfy-pak-unity-ops = {
    Unit = {
      Description = "Pak-Unity status alerts via ntfy";
      After = [
        "graphical-session.target"
        "network-online.target"
      ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.ntfy}/bin/ntfy subscribe https://push.pak.academy/pak-unity-ops";
      Restart = "always";
      RestartSec = "30s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
