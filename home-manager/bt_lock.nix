{ pkgs, lib, ... }:
let
  # --- Personal values (edit here, NOT in lock.sh) ---------------------------
  btDeviceMac = "94:45:60:42:A7:99";
  wlanInterface = "wlp0s20f3";
  # No wired NIC on stellar; empty disables the LAN-trust probe.
  # Set to the dock interface name if one ever appears (ip link).
  lanInterface = "";
  systemUser = "inti";
  # Space-separated "SSID|BSSID" pairs — both must match (Evil Twin protection)
  # Home AP mesh roams across BSSIDs; list every known one.
  trustedNetworks = "Eventos|5c:5a:c7:29:7a:6f Eventos|5c:5a:c7:1e:e6:4f Eventos|5c:5a:c7:f2:78:af Eventos|5c:5a:c7:f2:78:a0 Eventos|5c:5a:c7:e2:35:af Eventos|5c:5a:c7:e2:35:a0 Eventos|5c:5a:c7:ea:8b:6f";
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
    zenity # GTK password/confirm dialogs (matches GNOME/Niri desktop)
    pamtester # PAM authentication from the command line
    procps # pkill — cleanup of stale dialogs
    util-linux # rfkill — radio self-heal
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
              zenity # GTK dialogs
              pamtester
              procps # pkill
              util-linux # rfkill
              systemd # loginctl
              gawk # awk
              gnugrep # grep
              coreutils # date, sleep, echo, touch, rm
            ]
          )
        }"
        # DISPLAY / WAYLAND_DISPLAY are inherited from the user manager
        # environment (verified: both present via show-environment), so no
        # hardcode that could go stale across compositor restarts. DBUS stays
        # explicit: dialogs and notify-send die without it.
        # Update 1000 to your actual user ID (run: id -u)
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
        # Personal values — lock.sh reads these via ${} expansion
        "BT_DEVICE_MAC=${btDeviceMac}"
        "WLAN_INTERFACE=${wlanInterface}"
        "LAN_INTERFACE=${lanInterface}"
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
      Description = "Lock-event hook (guard evaluation + dispatcher start)";
      After = [ "graphical-session.target" ];
    };

    Service = {
      Type = "oneshot";
      ExecStart = "%h/nix/scripts/lock-hook.sh";
      # A failing guard must not fail session-lock.target.
      SuccessExitStatus = "0 1";
      # The hook reads trust context from the environment (same values as
      # bt-proximity-lock). Without TRUSTED_NETWORKS the network guard can
      # never pass and full runs stay dead code. Explicit PATH instead of
      # inherited manager PATH: iw/iwgetid come from the user profile.
      Environment = [
        "PATH=${
          lib.makeBinPath (
            with pkgs;
            [
              bash
              systemd # loginctl, systemctl
              upower # battery state
              wirelesstools # iwgetid
              iw # BSSID detection
              gawk
              gnugrep
              coreutils # id
              util-linux # logger
            ]
          )
        }"
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
        "WLAN_INTERFACE=${wlanInterface}"
        "TRUSTED_NETWORKS=${trustedNetworks}"
        "TRUSTED_ROUTER_IP=${trustedRouterIp}"
        "TRUSTED_ROUTER_MAC=${trustedRouterMac}"
        "SYSTEM_USER=${systemUser}"
      ];
    };

    Install = {
      WantedBy = [ "session-lock.target" ];
    };
  };

}
