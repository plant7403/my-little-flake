{ pkgs, ... }:
{
  # NOTE: pkgs.ntfy is the PYTHON client (send/done/shell-integration
  # only, no `subscribe`) — it crash-loops this unit. The ntfy.sh Go
  # client (pkgs.ntfy-sh) implements `subscribe`. Do not switch back.
  home.packages = [ pkgs.ntfy-sh ];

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
      ExecStart = "${pkgs.ntfy-sh}/bin/ntfy subscribe https://push.pak.academy/pak-unity-ops";
      Restart = "always";
      RestartSec = "30s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
