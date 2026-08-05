{ pkgs, lib, ... }:
{
  home.packages = with pkgs; [
    bluez # bluetoothctl — Bluetooth management
    iw # iw dev — WiFi BSSID detection
    wirelesstools # iwgetid — WiFi SSID detection
    iproute2 # ip link — network interface status
    iputils # arp, ping — router MAC verification
    libnotify # notify-send — desktop notifications
    kdePackages.kdialog # GUI password/confirm dialogs (KDE Plasma)
    pamtester # PAM authentication from the command line
  ];

  # ---------------------------------------------------------------------------
  # Deploy the script into your home directory
  # Place lock.sh at: ~/nix/scripts/lock.sh (relative to your flake root)
  # ---------------------------------------------------------------------------
  home.file."nix/scripts/lock.sh" = {
    source = ./lock.sh;
    executable = true;
    force = true; # Allow Home Manager to overwrite manual edits
  };

  # ---------------------------------------------------------------------------
  # Systemd user service
  # Runs as your user, starts with your graphical session
  # ---------------------------------------------------------------------------
  systemd.user.services.bt-proximity-lock = {
    Unit = {
      Description = "Bluetooth Proximity Lock";
      After = [
        "graphical-session.target"
        "bluetooth.target"
        "network.target"
      ];
      PartOf = [ "graphical-session.target" ];
    };

    Service = {
      Type = "simple";
      ExecStart = "%h/nix/scripts/lock.sh";
      Restart = "always";
      RestartSec = "5";

      # Explicit PATH so the service can find all required tools
      # (systemd user services don't inherit your shell PATH)
      Environment = [
        "PATH=${
          lib.makeBinPath (
            with pkgs;
            [
              bash
              bluez # bluetoothctl
              iw # iw
              wirelesstools # iwgetid
              iproute2 # ip, arp
              iputils # ping
              libnotify # notify-send
              kdePackages.kdialog
              pamtester
              systemd # loginctl
              gawk # awk
              gnugrep # grep
              coreutils # date, sleep, echo, touch, rm
            ]
          )
        }"
        "DISPLAY=:0"
        # Update 1000 to your actual user ID (run: id -u)
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
      ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

}
