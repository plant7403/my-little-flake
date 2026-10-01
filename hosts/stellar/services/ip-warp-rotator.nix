# ip-warp-rotator — native port of the cluster's warp-rotator container
# (c2r19s1 ~/opencode-ip-rotator, compose service warp-rotator). No Docker:
# systemd runs the same fork rotator.py (vendored ./ip-rotator-src) as root
# so warp-cli can drive the host daemon — the native equivalent of
# privileged + NET_ADMIN + /dev/net/tun in the container.
#
# Rotation (every WARP_ROTATION_INTERVAL, default 300s) churns the HOST WARP
# identity — owner accepted 2026-09-30 (bd my-little-flake-1u2p). Rotations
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
# NOTE :8001 binds 0.0.0.0 (hardcoded in rotator.py, no env knob). /health,
# /status, /rotate have no auth — same exposure the container had internally,
# except here LAN/tailnet can reach it (firewall default leaves it open on
# trusted interfaces). /rotate only triggers a rotation; patch the bind host
# in the vendored file if this ever matters.
{ pkgs, ... }:
let
  src = ./ip-rotator-src;
  # rotator.py needs only the :8001 API server deps + TLS-impersonated IP
  # checks. prometheus-client/jinja2/pydantic/websockets are proxy-only.
  pyEnv = pkgs.python3.withPackages (p: [
    p.fastapi
    p.uvicorn
    p."curl-cffi"
  ]);
  stateDir = "/var/lib/opencode-ip-rotator";
in
{
  systemd.services.ip-warp-rotator = {
    description = "opencode-ip-rotator WARP rotation loop (warp-cli, :8001 status)";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    # warp-cli resolved via PATH (rotator.py uses shutil.which + fallbacks).
    path = [ pkgs.cloudflare-warp ];
    environment = {
      METRICS_DB_PATH = "${stateDir}/metrics.db";
      PROXY_LIST_FILE = "${stateDir}/proxies.txt";
      WARP_CHECK_ENDPOINT = "https://opencode.ai";
      WARP_CHECK_INTERVAL = "15";
      WARP_ROTATION_INTERVAL = "300";
      # manager.py is a docker-compose recycle hook — absent natively, and the
      # default threshold (50 rotations ≈ 4h) would exec it. Neutralized.
      AUTO_RECYCLE_THRESHOLD = "999999999";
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
