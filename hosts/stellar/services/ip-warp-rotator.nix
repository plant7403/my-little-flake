# ip-warp-rotator — native port of the cluster's warp-rotator container
# (c2r19s1 ~/opencode-ip-rotator, compose service warp-rotator). No Docker:
# systemd runs the same fork rotator.py (vendored ./ip-rotator-src) as root
# so warp-cli can drive the host daemon — the native equivalent of
# privileged + NET_ADMIN + /dev/net/tun in the container.
#
# Rotation (every WARP_ROTATION_INTERVAL, default 300s) churns the WARP
# SOCKS5 identity (proxy mode, 127.0.0.1:40000) — host egress is unchanged.
# Previously the HOST identity churned (owner accepted 2026-09-30,
# bd my-little-flake-1u2p). Rotations
# defer past active stream leases (shared metrics.db, written by the proxy)
# and force after sustained deferral. proxies.txt is empty → WARP-only
# rotation, same as the cluster.
#
# Preconditions (NOT managed here): warp-svc running as root with an enrolled
# identity (`warp-cli --accept-tos status` → Connected). No systemd ordering
# against it — no unit file owns that daemon (root PID, PPID 1, launched
# outside systemd). Without a reachable daemon every rotation attempt fails
# loudly every 300s. Post-rebuild verify: journalctl -u ip-warp-rotator +
# curl 127.0.0.1:8001/status.
#
# NOTE :8001 binds 127.0.0.1 (was 0.0.0.0 until my-little-flake-olql). The
# endpoints /health, /status and /rotate still have no auth, so the bind is
# the only control: /rotate triggers a forced egress rotation for this host,
# and on 0.0.0.0 any peer on a trusted LAN/tailnet interface could call it.
# The only consumer is the local proxy via WARP_ROTATOR_URL=127.0.0.1:8001,
# so loopback is sufficient. Do not widen the bind without adding auth.
{ pkgs, ... }:
let
  src = ./ip-rotator-src;
  # rotator.py serves the :8001 API via uvicorn + does TLS-impersonated
  # IP checks. Needs websockets too: without a WS library the journal
  # fills with "No supported WebSocket library detected" warnings
  # (same 500-hunt-B class of fix as the proxy, Sep-22).
  pyEnv = pkgs.python3.withPackages (p: [
    p.fastapi
    p.uvicorn
    p."curl-cffi"
    p.websockets
  ]);
  stateDir = "/var/lib/opencode-ip-rotator";
in
{
  systemd.services.ip-warp-rotator = {
    description = "opencode-ip-rotator WARP rotation loop (warp-cli, :8001 status)";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    # warp-cli / nym-vpnc resolved via PATH (rotator.py uses shutil.which + fallbacks).
    # nym-vpnc drives rotate_nym(): it only reconnects an already-connected tunnel.
    path = [
      pkgs.cloudflare-warp
      pkgs.nym-vpn-core
    ];
    environment = {
      METRICS_DB_PATH = "${stateDir}/metrics.db";
      PROXY_LIST_FILE = "${stateDir}/proxies.txt";
      WARP_CHECK_ENDPOINT = "https://opencode.ai";
      WARP_CHECK_INTERVAL = "15";
      WARP_ROTATION_INTERVAL = "300";
      # manager.py is a docker-compose recycle hook — absent natively, and the
      # default threshold (50 rotations ≈ 4h) would exec it. Neutralized.
      AUTO_RECYCLE_THRESHOLD = "999999999";
      WARP_SOCKS5_PROXY = "socks5://127.0.0.1:40000";
    };
    serviceConfig = {
      Type = "simple";
      WorkingDirectory = stateDir;
      ExecStart = "${pyEnv}/bin/python ${src}/rotator.py";
      Restart = "on-failure";
      RestartSec = "10s";
      StateDirectory = "opencode-ip-rotator";
    };
  };
}
