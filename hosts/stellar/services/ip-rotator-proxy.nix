# ip-rotator-proxy — cluster fork snapshot (c2r19s1 ~/opencode-ip-rotator,
# pulled 2026-09-30; upstream alztrk + 5 local commits: probe unconfirmed
# ids first, /metrics source + degrade warn, advertise served models only,
# rotation counts on egress-network change) + SSE verbatim-replay backport
# 2026-10-02 from ~/Projects/opencode-ip-rotator fix/verified-fixes
# (7119447/4e53cd8: blank separators survive the head-buffer, no fused
# events). Vendored under ./ip-rotator-src
# because the fork lives only on the cluster (its remote is upstream alztrk,
# commits unpushed) — no fetchFromGitHub hash exists for it. Re-pull on
# cluster changes; long-term fix is pushing the fork to a remote + pinning.
#
# Pair with ./ip-warp-rotator.nix (rotation every 300s). WARP runs in proxy
# mode (SOCKS5 127.0.0.1:40000): rotation does `disconnect, registration
# delete/new, connect` on the SOCKS identity only, so host egress is
# unchanged. Previously (until proxy-mode switch) rotation churned the HOST
# identity — owner had accepted that 2026-09-30 (bd my-little-flake-1u2p).
# No Docker anywhere.
#
# Binds 0.0.0.0:8000. Owner opened it to the LAN + tailnet on 2026-10-02
# (firewall 8000 in hosts/stellar/configuration.nix; tailscale0 is trusted
# regardless). Upstream has no auth on any endpoint, so this bind is the
# whole access control: reachable == spendable Zen quota over the rotating
# WARP identity. Restore the loopback bind + drop the firewall port to
# re-close it.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Vendored fork files (./ip-rotator-src): server.py resolves templates via
  # Path(__file__).parent and imports rotator.py/rate_limits.py from its own
  # directory — keep all four files + templates/ together.
  src = ./ip-rotator-src;
  # README requirements.txt plus p.websockets: without a WS library the
  # journal fills with "No supported WebSocket library detected" warnings
  # (500-hunt-B fix, Sep-22). uvloop/httptools still unneeded.
  pyEnv = pkgs.python3.withPackages (p: [
    p.fastapi
    p.uvicorn
    p.pydantic
    p."curl-cffi"
    p.jinja2
    p.prometheus-client
    p.websockets
    # zen_session.py (the opencode-session upstream) uses requests. It is NOT
    # pulled in by any of the above: without it, `import zen_session` at
    # server.py module scope raises ImportError and the whole proxy fails to
    # start, not just the fallback. Verified against this exact package set.
    p.requests
  ]);
  stateDir = "/var/lib/opencode-ip-rotator";
  # Already null-or-string via the option type -- `// null` would fail, since
  # `//` needs a set on the right and the default IS null.
  rotateToken = config.services.ip-rotator-proxy.rotateToken;
  proxyEnv = {
    METRICS_DB_PATH = "${stateDir}/metrics.db";
    PROXY_LIST_FILE = "${stateDir}/proxies.txt";
    OPENCODE_ZEN_HOST = "0.0.0.0";
    OPENCODE_ZEN_PORT = "8000";
    # Rotator listens on :8001 (./ip-warp-rotator.nix): /metrics reads its
    # /status, /api/rotate triggers rotation. Proxy tolerates its absence
    # (∼4s /status timeout, /api/rotate 503) during early boot.
    WARP_ROTATOR_URL = "http://127.0.0.1:8001";
    CUSTOM_OUTBOUND_PROXY = "socks5://127.0.0.1:40000";
    # server.py imports get_public_ip from rotator for the dashboard's
    # verified_public_ip: point it at the same WARP SOCKS5 so the dashboard
    # reports the WARP egress, not the host IP.
    WARP_SOCKS5_PROXY = "socks5://127.0.0.1:40000";
    # Session upstream: on a Zen free-tier refusal, server.py re-serves the
    # request through a local `opencode serve` session. The gate is about the
    # route, not the model -- the same id that 403s on the direct HTTP path
    # generates normally inside a session. Set to "0" to disable the fallback
    # and restore the old behaviour of surfacing the 403 verbatim.
    SESSION_UPSTREAM_ENABLED = "1";
    OPENCODE_SESSION_BASE = "http://127.0.0.1:3000";
    # The session path egresses from the host route (the nym exit when NymVPN is
    # up), which WARP rotation never moves. On a session-reported quota wall the
    # proxy asks the rotator (POST :8001/rotate?layer=nym) for a new nym exit.
    # The rotator refuses when nym is not connected and rate-limits reconnects.
    NYM_ROTATE_ON_QUOTA = "1";
    # 500-hunt-B fix (Sep-22): default 8-attempt loop outlasts every client
    # timeout on hopeless 500s; 3 fails fast into a 503 (~10-12s). 429s
    # pass through immediately either way — this knob never touches them.
    MAX_RETRIES_ON_429 = "3";
    # Rotate token: when set, /api/rotate requires this credential (unset = fail closed).
    # The unit binds 0.0.0.0:8000; an operator who wants the dashboard button
    # must set services.ip-rotator-proxy.rotateToken to a non-null value.
    IP_ROTATOR_ROTATE_TOKEN = (if rotateToken != null then rotateToken else "");
  };
in
{
  options.services.ip-rotator-proxy = {
    rotateToken = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "s3cret-rotate-token";
      description = ''
        Credential that `/api/rotate` requires, sent as the `x-api-key`
        header. The unit binds 0.0.0.0:8000, so leaving this null makes the
        endpoint refuse every caller -- that is deliberate (fail closed), not
        an oversight. Set a value to re-enable manual rotation and the
        dashboard's Rotate IP button; the dashboard reads the same value.
      '';
    };
  };

  config.systemd.services.ip-rotator-proxy = {
    description = "opencode-ip-rotator proxy server (0.0.0.0:8000, rotates via ip-warp-rotator)";
    wantedBy = [ "multi-user.target" ];
    after = [
      "network-online.target"
      "ip-warp-rotator.service"
    ];
    wants = [ "network-online.target" ];
    environment = proxyEnv;
    serviceConfig = {
      Type = "simple";
      # server.py resolves templates via Path(__file__).parent and imports
      # rotator.py from its own directory, so run it straight from the
      # vendored store path: no tmpfiles symlinks (a fresh switch starts
      # the service before tmpfiles-setup would create them — crash-loop,
      # Sep-30). Only metrics.db/proxies.txt live in the state dir
      # (absolute env).
      WorkingDirectory = stateDir;
      ExecStart = "${pyEnv}/bin/python ${src}/server.py";
      Restart = "on-failure";
      RestartSec = "5s";
      StateDirectory = "opencode-ip-rotator";
    };
  };
}
