{ pkgs, lib, ... }:
let
  # --- Personal values (edit here, NOT in lock.sh) ---------------------------
  btDeviceMac = "94:45:60:42:A7:99";
  wlanInterface = "wlp0s20f3";
  systemUser = "inti";
  # Space-separated "SSID|BSSID" pairs — both must match (Evil Twin protection)
  trustedNetworks = "Eventos|5c:5a:c7:29:7a:6f";
  trustedRouterIp = "192.168.1.1";
  trustedRouterMac = "AA:BB:CC:DD:EE:FF";
in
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
  # Deploy scripts into your home directory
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
        # Personal values — lock.sh reads these via ${} expansion
        "BT_DEVICE_MAC=${btDeviceMac}"
        "WLAN_INTERFACE=${wlanInterface}"
        "SYSTEM_USER=${systemUser}"
        "TRUSTED_NETWORKS=${trustedNetworks}"
        "TRUSTED_ROUTER_IP=${trustedRouterIp}"
        "TRUSTED_ROUTER_MAC=${trustedRouterMac}"
      ];
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # ---------------------------------------------------------------------------
  # Lock-event hook service
  # Runs on every screen lock via session-lock.target (activated by
  # systemd-lock-handler when logind emits Lock signal).
  # Covers: noctalia lock, loginctl lock-session, noctalia-idle auto-lock.
  # Evaluates guards (power, network, lock state) and starts dispatcher.
  # See opencode-dispatcher.nix for the dispatcher service.
  # ---------------------------------------------------------------------------
  systemd.user.services.lock-hook = {
    Unit = {
      Description = "Lock-event hook (d6f dispatcher placeholder)";
      After = [ "graphical-session.target" ];
    };

    Service = {
      Type = "oneshot";
      ExecStart = "%h/nix/scripts/lock-hook.sh";
      # Tolerate failure so the tree stays green during d6f development
      SuccessExitStatus = "0 1";
    };

    Install = {
      WantedBy = [ "session-lock.target" ];
    };
  };

}
