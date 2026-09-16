{ pkgs, lib, ... }:
{
  # ---------------------------------------------------------------------------
  # Deploy scripts
  # ---------------------------------------------------------------------------
  home.file."nix/scripts/opencode-dispatcher.sh" = {
    source = ./opencode-dispatcher.sh;
    executable = true;
    force = true;
  };

  home.file."nix/scripts/lock-hook.sh" = {
    source = ./lock-hook.sh;
    executable = true;
    force = true;
  };

  # ---------------------------------------------------------------------------
  # opencode-background.service — triggered by lock-hook on every lock
  #
  # Type=oneshot: runs once, exits when opencode finishes.
  # The lock-hook writes GUARD_EXIT to $XDG_RUNTIME_DIR/opencode-dispatcher-guard
  # which the dispatcher reads on startup.
  #
  # Explicit PATH via lib.makeBinPath (same pattern as bt_lock.nix).
  # ---------------------------------------------------------------------------
  systemd.user.services.opencode-background = {
    Unit = {
      Description = "Background opencode dispatcher (lock-triggered)";
      After = [
        "graphical-session.target"
      ];
      PartOf = [ "graphical-session.target" ];
    };

    Service = {
      Type = "oneshot";
      ExecStart = "%h/nix/scripts/opencode-dispatcher.sh";
      # Give opencode enough time for a dispatch run (5 min default, can be killed on unlock)
      TimeoutStartSec = "300";

      Environment = [
        "PATH=${
          lib.makeBinPath (
            with pkgs;
            [
              # Core tools
              bash
              coreutils
              gnused
              gnugrep
              jq
              findutils

              # opencode
              opencode

              # Beads issue tracker
              beads

              # Nix tooling
              nix
              nixfmt-tree

              # System inspection
              systemd
              upower
              iw
              wirelesstools
              iputils

              # Notifications
              libnotify

              # Git (read-only)
              git
            ]
          )
        }"
        "DISPLAY=:0"
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
        "WLAN_INTERFACE=wlp0s20f3"
        "TRUSTED_NETWORKS=Eventos|5c:5a:c7:29:7a:6f"
        "TRUSTED_ROUTER_IP=192.168.1.1"
        "TRUSTED_ROUTER_MAC=AA:BB:CC:DD:EE:FF"
        "SYSTEM_USER=inti"
      ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
