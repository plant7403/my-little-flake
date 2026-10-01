{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.modules.session-sandbox;
  # Prototype scope: exactly ONE session. Multi-session (sess-s1, ...) comes
  # after this proves out (bd my-little-flake-mx2a). No proxy wiring anywhere here.
  session = "sess-s0";
  subnet = "192.168.100.0/24";
  hostAddr = "192.168.100.1";
  localAddr = "192.168.100.10";
  stateDir = "/var/lib/${session}";
in
{
  options.modules.session-sandbox = {
    enable = mkEnableOption "per-session container sandbox prototype (own WARP egress IP + demo Postgres)";
  };

  config = mkIf cfg.enable {
    boot.enableContainers = true;

    # Uplink-agnostic egress for the session netns: veth trusted + forward,
    # MASQUERADE without -o so it survives uplink changes (incl. host WARP).
    networking.networkmanager.unmanaged = [ "interface-name:ve-*" ];
    networking.firewall.trustedInterfaces = [ "ve-+" ];
    networking.firewall.extraCommands = ''
      iptables -t nat -C POSTROUTING -s ${subnet} -j MASQUERADE 2>/dev/null \
        || iptables -t nat -A POSTROUTING -s ${subnet} -j MASQUERADE
    '';
    networking.firewall.extraStopCommands = ''
      iptables -t nat -D POSTROUTING -s ${subnet} -j MASQUERADE 2>/dev/null || true
    '';
    boot.kernel.sysctl."net.ipv4.ip_forward" = mkDefault 1;

    # Per-session identity + pgdata survive reboot (impermanent host).
    systemd.tmpfiles.rules = [ "d ${stateDir} 0755 root root -" ];
    environment.persistence."/persist".directories = mkIf config.modules.impermanence.enable [
      stateDir
    ];

    containers.${session} = {
      autoStart = true;
      # Stateless root: rebuilt each boot, identity re-attached from stateDir.
      # /nix/store is shared from the host read-only by the container runtime.
      ephemeral = true;
      privateNetwork = true;
      hostAddress = hostAddr;
      localAddress = localAddr;
      bindMounts.${session} = {
        hostPath = stateDir;
        mountPoint = stateDir;
        isReadOnly = false;
      };
      config =
        { pkgs, ... }:
        {
          system.stateVersion = "25.11";
          networking.hostName = session;

          systemd.tmpfiles.rules = [ "d ${stateDir}/pgdata 0700 postgres postgres -" ];

          # Demo extra service: localhost-only inside the session netns.
          # (listen_addresses is already pinned to 127.0.0.1 by the
          # container module — do not re-set it, definition would clash.)
          services.postgresql = {
            enable = true;
            dataDir = "${stateDir}/pgdata";
          };

          # Own WARP egress identity: wgcf registers ONCE (stable identity in
          # stateDir), kernel WireGuard carries traffic. No warp-cli daemon.
          systemd.services."${session}-warp" = {
            description = "Per-session WARP egress identity (wgcf + kernel WireGuard)";
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];
            wantedBy = [ "multi-user.target" ];
            path = with pkgs; [
              wgcf
              wireguard-tools
              curl
              iproute2
              coreutils
              gnugrep
            ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
            };
            script = ''
              set -euo pipefail
              cd ${stateDir}
              if [ ! -f wgcf-profile.conf ]; then
                echo "[${session}-warp] registering new WARP identity..."
                wgcf register --accept-tos
              fi
              mkdir -p /etc/wireguard
              # Strip DNS: container keeps host resolv.conf (nspawn bind);
              # tunnel DNS via resolvconf would fail on the read-only bind.
              grep -v '^DNS' wgcf-profile.conf > /etc/wireguard/warp.conf
              chmod 600 /etc/wireguard/warp.conf
              wg-quick down warp 2>/dev/null || true
              wg-quick up warp
              echo "[${session}-warp] session egress IP:"
              curl -s --max-time 20 ifconfig.me | tee egress-ip
              echo
            '';
          };
        };
    };
  };
}
