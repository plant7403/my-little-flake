{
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

  # Nym's nftables output/input chains end in `reject` / policy drop, so
  # tailnet packets never reach tailscale0. Re-add the two exceptions each
  # time the daemon recreates its table on connect. Table 333's own default
  # route also swallows forwarded/local replies to the nymvpn container
  # subnet (192.168.101.0/24, veth ve-nymvpn) because it has no
  # more-specific entry there. That route gets wiped by nym-vpnd route
  # refreshes that do NOT always emit an `add table inet nym` event (observed:
  # the entry vanished ~20min after being restored with no such event logged),
  # so poll on a short timer in addition to the event watch.
  tailnetBypass = pkgs.writeShellScript "tailscale-nym-firewall" ''
    set -eu
    IP=${pkgs.iproute2}/bin/ip
    NFT=${pkgs.nftables}/bin/nft

    apply() {
      $NFT list table inet nym >/dev/null 2>&1 || return 0
      # Nym's pref-0 rule sends unmarked packets to table 333 and refreshes
      # its default route on each connect; restore just the tailnet there.
      $IP route replace 100.64.0.0/10 dev tailscale0 table 333 2>/dev/null || true
      $IP route replace 192.168.101.0/24 dev ve-nymvpn table 333 2>/dev/null || true
      if ! $NFT list chain inet nym output 2>/dev/null | grep -Fq 'ip daddr 100.64.0.0/10 accept'; then
        $NFT insert rule inet nym output position 0 ip daddr 100.64.0.0/10 accept
      fi
      if ! $NFT list chain inet nym input 2>/dev/null | grep -Fq 'iif "tailscale0" accept'; then
        $NFT insert rule inet nym input position 0 iif tailscale0 accept
      fi
    }

    apply
    ( while sleep 15; do apply; done ) &
    $NFT monitor | while read -r line; do
      case "$line" in
        *'add table inet nym'*) apply ;;
      esac
    done
  '';
in
{
  # =========================================================
  # PACKAGES
  # =========================================================

  environment.systemPackages = [
    pkgs.nym-vpn-core
    pkgs.nym-vpnd-polkit-policy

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

  # polkit-kde-agent-1 REMOVED 2026-10-02 (package + the hand-rolled
  # systemd.user.services.polkit-kde-agent that used to be defined here).
  # It fought services.polkit-gnome.enable = true
  # (home-manager/desktop/extensions.nix) for the same slot. Polkit allows ONE
  # authentication agent per subject, so the loser always died with
  # "An authentication agent already exists for the given subject" -> restart
  # loop -> start-limit-hit -> a permanently failed user unit on every login.
  # polkit-gnome is the keeper: the klj5 comment in extensions.nix records why
  # it was added (noctalia's built-in agent never registers on the bus, so
  # pkexec fell back to the helper and died with "conversation failed").
  # The Wayland-socket pinning the old unit carried (WAYLAND_DISPLAY=wayland-1,
  # QT_QPA_PLATFORM=wayland;xcb) existed because the agent started before niri
  # exported the socket; polkit-gnome is a GTK app that inherits the session
  # environment from graphical-session.target and never had that race.

  # =========================================================
  # NYM DAEMON
  # =========================================================

  systemd.services.nym-vpnd = {
    description = "nym-vpnd daemon";

    # Started at boot so nym-vpnc / nym-vpn-app always find the RPC socket.
    # The daemon idles until a client asks it to connect; it does not touch
    # routing while disconnected.
    wantedBy = [ "multi-user.target" ];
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

  # Runs as root so it can write the nym table; idle until a table appears.
  systemd.services.tailscale-nym-firewall = {
    description = "Allow Tailscale traffic through the NymVPN firewall";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "simple";
      Restart = "always";
      ExecStart = "${tailnetBypass}";
    };
  };

  # =========================================================
  # END OF MIME ASSOCIATIONS BLOCK
  # =========================================================
}
