{
  lib,
  config,
  pkgs,
  ...
}:

# Required on NixOS:
# without these tools in the service PATH,
# NymVPN may fail at tunnel setup with:
#
# Error(TunDevice)
#
# even when:
# - /dev/net/tun exists
# - tun kernel module is loaded
# - the daemon runs as root

let
  # Users allowed to access the NymVPN daemon through Polkit.
  # Change this to your local username(s).
  allowedNymVpnUsers = [
    "inti"
  ];
in
{
  # =========================================================
  # PACKAGES
  # =========================================================

  environment.systemPackages = [
    pkgs.nym-vpn-core
    pkgs.nym-vpnd-polkit-policy

    pkgs.kdePackages.polkit-kde-agent-1
    pkgs.xdg-utils

    # =====================================================
    # COMMENT THESE 2 LINES IF USING THE FLATPAK GUI CLIENT
    # =====================================================

    pkgs.nym-vpn-app
    pkgs.nym-vpn-desktop
  ];
  services.flatpak.enable = true;
  users.users."inti" = {
    packages = with pkgs; [
      flatpak
    ];
  };

  # =========================================================
  # POLKIT
  # =========================================================

  security.polkit = {
    enable = true;

    extraConfig = ''
      polkit.addRule(function(action, subject) {
        var allowedUsers = ${builtins.toJSON allowedNymVpnUsers};

        if (action.id == "com.nymvpn.vpnd.unix-access" &&
            allowedUsers.indexOf(subject.user) >= 0) {
          return polkit.Result.YES;
        }
      });
    '';
  };

  systemd.user.services.polkit-kde-agent = {
    description = "KDE Polkit authentication agent";

    wantedBy = [ "graphical-session.target" ];
    # Order AFTER the target and the niri compositor so the Wayland socket
    # exists before Qt picks a platform plugin (2026-09-09: first start
    # ABRTed with "Failed to create wl_display" + "no Qt platform plugin
    # could be initialized"; the on-failure restart 1s later succeeded).
    after = [
      "graphical-session.target"
      "niri.service"
    ];
    partOf = [ "graphical-session.target" ];

    # Fix HIGH-1 (2026-09-08): agent ABRTed x2 at login with
    # "Failed to create wl_display" because the user manager had not yet
    # imported WAYLAND_DISPLAY when graphical-session.target pulled this unit
    # (niri only runs dbus-update-activation-environment for WAYLAND_DISPLAY,
    # never `systemctl --user import-environment`, so the first starts raced
    # the import; QT_QPA_PLATFORM=wayland was already requested, hence Qt
    # tried the wayland plugin with no socket). Pin both at unit level so the
    # agent no longer depends on manager import timing. Socket name matches
    # the live niri session (wayland-1, see NIRI_SOCKET). "wayland;xcb"
    # fallback (2026-09-09) lets Qt fall back to XWayland instead of ABRTing
    # if the Wayland socket is still missing at first start.
    environment = {
      WAYLAND_DISPLAY = "wayland-1";
      QT_QPA_PLATFORM = "wayland;xcb";
    };

    serviceConfig = {
      Type = "simple";

      ExecStart = "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1";

      Restart = "on-failure";
    };
  };

  # =========================================================
  # NYM DAEMON
  # =========================================================

  systemd.services.nym-vpnd = {
    description = "nym-vpnd daemon";

    # on-demand: start manually with `systemctl start nym-vpnd` or via alias
    wantedBy = lib.mkForce [ ];
    before = [ "network-online.target" ];

    after = [
      "NetworkManager.service"
      "systemd-resolved.service"
    ];

    # Required on NixOS:
    # upstream expects these networking tools in PATH.
    # Without this block, this setup reproduced:
    #
    # Error(TunDevice)

    path = [
      pkgs.iproute2
      pkgs.iptables
      pkgs.nftables
      pkgs.coreutils
    ];

    startLimitBurst = 6;
    startLimitIntervalSec = 24;

    serviceConfig = {
      ExecStart = "${pkgs.nym-vpn-core}/bin/nym-vpnd -v run-as-service";

      Restart = "always";
      RestartSec = 2;

      # Required for tunnel creation.

      AmbientCapabilities = [
        "CAP_NET_ADMIN"
        "CAP_NET_RAW"
        "CAP_NET_BIND_SERVICE"
      ];

      CapabilityBoundingSet = [
        "CAP_NET_ADMIN"
        "CAP_NET_RAW"
        "CAP_NET_BIND_SERVICE"
      ];

      NoNewPrivileges = false;
      PrivateNetwork = false;
    };
  };

  # =========================================================
  # MIME ASSOCIATIONS - COMMENT THIS BLOCK IF USING FLATPAK
  # =========================================================
  #
  # Needed only for the AppImage GUI client and browser/deep-link callbacks.
  # The Flatpak client should provide its own .desktop file and URI handlers.

  xdg.mime.enable = true;

  xdg.mime.defaultApplications = {
    "x-scheme-handler/nymvpn" = "nym-vpn.desktop";
    "x-scheme-handler/nym-vpn" = "nym-vpn.desktop";
  };

  # =========================================================
  # END OF MIME ASSOCIATIONS BLOCK
  # =========================================================
}
