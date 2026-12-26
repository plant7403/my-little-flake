# victoriametrics.nix — stellar metrics + the remote nix builder (c2r19s1)
{
  config,
  pkgs,
  lib,
  ...
}:

let
  # Builder Tailscale IP, literal on purpose: stellar's DNS is owned by WARP
  # (--accept-dns=false), so MagicDNS names do not resolve here.
  builderIp = "100.64.0.18";

  # The builder's opencode-rotator proxy serves JSON at /health and /metrics,
  # not Prometheus text, so VM cannot scrape it. This adapter polls both
  # endpoints and republishes four gauges on loopback for the scrape job below.
  rotatorAdapter = pkgs.writeText "builder-rotator-adapter.py" ''
    #!/usr/bin/env python3
    """builder-rotator-adapter -- republish the builder's rotator proxy state as
    Prometheus gauges on 127.0.0.1:9116.

    The builder (${builderIp}) runs the opencode-rotator proxy, whose /health
    and /metrics answer JSON rather than Prometheus text, so VictoriaMetrics
    cannot scrape them. This adapter polls both endpoints every 60s and serves:

      builder_rotator_up               1 when both endpoints answered, else 0
      builder_rotator_uptime_seconds   proxy uptime
      builder_rotator_rotations_total  rotations performed since proxy start
      builder_rotator_active_flows     in-flight requests or streams

    Field names drift between upstream revisions, so lookups are tolerant: the
    first matching key wins, searched at the top level first and then a few
    levels deep. Values are read as plain numbers or duration strings ("3600",
    "12m"). A failing endpoint only clears builder_rotator_up; the other three
    gauges hold their last known value so a blip does not punch holes in the
    graphs. Unseen gauges are NaN, which VM renders as a gap.
    """

    import http.server
    import json
    import re
    import sys
    import threading
    import time
    import urllib.error
    import urllib.request

    BUILDER = "http://${builderIp}:8000"
    LISTEN_HOST = "127.0.0.1"
    LISTEN_PORT = 9116
    POLL_SECONDS = 60
    TIMEOUT_SECONDS = 10

    # endpoint -> {metric name: candidate field names, first match wins}
    SOURCES = (
      (
        "/health",
        {
          "builder_rotator_uptime_seconds": (
            "uptime_seconds",
            "uptime",
            "uptime_s",
            "seconds_up",
          ),
        },
      ),
      (
        "/metrics",
        {
          "builder_rotator_rotations_total": (
            "rotations_total",
            "rotations",
            "total_rotations",
            "rotations_count",
            "rotation_count",
          ),
          "builder_rotator_active_flows": (
            "active_flows",
            "active_flow",
            "active",
            "active_connections",
            "active_streams",
            "in_flight",
            "flows",
          ),
        },
      ),
    )

    HELP = {
      "builder_rotator_up": "1 if the builder rotator proxy answered /health and /metrics",
      "builder_rotator_uptime_seconds": "Rotator proxy uptime in seconds",
      "builder_rotator_rotations_total": "Rotations performed since proxy start",
      "builder_rotator_active_flows": "In-flight requests or streams on the proxy",
    }

    DURATION = re.compile(r"^(\d+(?:\.\d+)?)\s*(ms|s|m|h|d)?$", re.IGNORECASE)
    UNITS = {"ms": 0.001, "s": 1.0, "m": 60.0, "h": 3600.0, "d": 86400.0}

    LOCK = threading.Lock()
    STATE = {
      "builder_rotator_up": 0.0,
      "builder_rotator_uptime_seconds": float("nan"),
      "builder_rotator_rotations_total": float("nan"),
      "builder_rotator_active_flows": float("nan"),
    }


    def to_number(value):
      """Numbers pass through; duration-ish strings become seconds."""
      if isinstance(value, bool):
        return None
      if isinstance(value, (int, float)):
        return float(value)
      if isinstance(value, str):
        match = DURATION.match(value.strip())
        if match:
          return float(match.group(1)) * UNITS[(match.group(2) or "s").lower()]
      return None


    def find_number(doc, names, depth=0):
      """First number stored under any of names, top level first."""
      wanted = set(names)
      if isinstance(doc, dict):
        for key, value in doc.items():
          if key.lower() in wanted:
            number = to_number(value)
            if number is not None:
              return number
        if depth < 3:
          for value in doc.values():
            number = find_number(value, names, depth + 1)
            if number is not None:
              return number
      elif isinstance(doc, list) and depth < 3:
        for value in doc:
          number = find_number(value, names, depth + 1)
          if number is not None:
            return number
      return None


    def fetch(path):
      request = urllib.request.Request(
        BUILDER + path, headers={"Accept": "application/json"}
      )
      with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
        return json.loads(response.read().decode("utf-8", "replace"))


    def poll():
      up = 1.0
      fresh = {}
      for path, wanted in SOURCES:
        try:
          doc = fetch(path)
        except (urllib.error.URLError, OSError, ValueError) as exc:
          up = 0.0
          sys.stderr.write("builder-rotator-adapter: %s failed: %s\n" % (path, exc))
          sys.stderr.flush()
          continue
        for metric, names in wanted.items():
          number = find_number(doc, names)
          if number is not None:
            fresh[metric] = number
      with LOCK:
        STATE["builder_rotator_up"] = up
        STATE.update(fresh)
      return up


    def poller():
      while True:
        time.sleep(POLL_SECONDS)
        poll()


    def render():
      with LOCK:
        snapshot = dict(STATE)
      lines = []
      for metric in sorted(snapshot):
        value = snapshot[metric]
        # NaN (never scraped yet) is spelled NaN in the exposition format.
        rendered = "NaN" if value != value else repr(float(value))
        lines.append("# HELP %s %s" % (metric, HELP[metric]))
        lines.append("# TYPE %s gauge" % metric)
        lines.append("%s %s" % (metric, rendered))
      return "\n".join(lines) + "\n"


    class Handler(http.server.BaseHTTPRequestHandler):
      protocol_version = "HTTP/1.1"

      def do_GET(self):
        if self.path.split("?")[0] not in ("/", "/metrics", "/health"):
          self.send_error(404)
          return
        body = render().encode("utf-8")
        self.send_response(200)
        self.send_header(
          "Content-Type", "text/plain; version=0.0.4; charset=utf-8"
        )
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

      def log_message(self, *args):
        pass  # VM scrapes every 60s; keep the journal clean


    poll()
    threading.Thread(target=poller, daemon=True).start()
    server = http.server.ThreadingHTTPServer((LISTEN_HOST, LISTEN_PORT), Handler)
    sys.stderr.write(
      "builder-rotator-adapter: polling %s every %ds, serving %s:%d/metrics\n"
      % (BUILDER, POLL_SECONDS, LISTEN_HOST, LISTEN_PORT)
    )
    sys.stderr.flush()
    server.serve_forever()
  '';

  # Timer-driven reachability probe for the two builder endpoints that feed the
  # metrics above: a silent scrape failure looks identical to a healthy builder,
  # so the loss has to surface as a failed unit instead. Failure handling
  # matches the repo-wide toplevel-overrides drop-in in
  # hosts/stellar/configuration.nix (OnFailure=failure-notification@%n.service),
  # repeated explicitly here so the intent survives that file's removal.
  builderHealthCheck = pkgs.writeShellApplication {
    name = "builder-health-check";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.gnugrep
      pkgs.jq
    ];
    text = ''
      set -euo pipefail

      builder_ip="${builderIp}"
      timeout=10

      fail() {
        printf 'builder-health-check: %s\n' "$*" >&2
        exit 1
      }

      # node-exporter must answer with real Prometheus text, not an error page.
      # Captured first, then matched: piping into grep -q would SIGPIPE curl and
      # trip pipefail.
      node_metrics="$(curl -fsS --max-time "$timeout" "http://$builder_ip:9100/metrics")" \
        || fail "http://$builder_ip:9100/metrics unreachable"
      grep -q '^node_uname_info' <<<"$node_metrics" \
        || fail "http://$builder_ip:9100/metrics carries no node_ series"

      # The rotator proxy /health must be 200 JSON. A known status field must not
      # report a failure value; an unknown schema passes once the body is an
      # object, so a future upstream field rename does not page anyone.
      health="$(curl -fsS --max-time "$timeout" "http://$builder_ip:8000/health")" \
        || fail "http://$builder_ip:8000/health unreachable"
      jq -e 'type == "object"' >/dev/null <<<"$health" \
        || fail "http://$builder_ip:8000/health is not a JSON object"
      jq -e '
        def oktext: tostring | ascii_downcase | test("^(ok|up|healthy|degraded|pass|passing|true|running|ready)[$]");
        if has("status") then (.status | oktext)
        elif has("state") then (.state | oktext)
        elif has("healthy") then (.healthy == true)
        else true end
      ' >/dev/null <<<"$health" \
        || fail "http://$builder_ip:8000/health reports an unhealthy status"

      printf 'builder-health-check: builder %s node-exporter and rotator proxy reachable\n' "$builder_ip"
    '';
  };
in
{
  # Default port: 8428
  services.victoriametrics = {
    enable = true;

    # VM ingests its own metrics internally via self-scrape (bypasses HTTP auth,
    # produces job="victoriametrics" series). The old HTTP scrape job ("victoriametrics")
    # and the copy-paste "btrfs" job (both targeted the same /metrics URL) are removed.
    # Low profile: infrequent self-scrape, small memory cap, 14d retention.
    extraOptions = [
      "-selfScrapeInterval=60s"
      "-selfScrapeJob=victoriametrics"
      "-selfScrapeInstance=localhost:8428"
      "-memory.allowedPercent=25"
      "-retentionPeriod=14d"
    ];
    prometheusConfig = {
      global = {
        #     scrape_intervals = "10s";
      };
      scrape_configs = [
        {
          job_name = "node-exporter";
          # stream_parse = true;
          scrape_interval = "60s";
          static_configs = [
            {
              targets = [ "127.0.0.1:9100" ];
              labels.type = "node";
            }
          ];
        }
        # Remote nix builder (c2r19s1) over Tailscale: Ubuntu node-exporter on
        # :9100. Explicit instance label so Grafana can split builder from
        # stellar node panels without relying on the auto target-derived label.
        {
          job_name = "builder-host";
          scrape_interval = "60s";
          static_configs = [
            {
              targets = [ "${builderIp}:9100" ];
              labels = {
                type = "node";
                instance = "builder-host";
              };
            }
          ];
        }
        # Rotator proxy state, republished by builder-rotator-adapter.service
        # (the builder's own /metrics is JSON). Loopback target, adapter bound
        # to 127.0.0.1 only.
        {
          job_name = "builder-rotator";
          scrape_interval = "60s";
          static_configs = [
            {
              targets = [ "127.0.0.1:9116" ];
              labels = {
                type = "rotator";
                instance = "builder-rotator";
              };
            }
          ];
        }
        # Local programs that already expose Prometheus /metrics on loopback:
        # Grafana, grain (microVM manager), VictoriaLogs, VictoriaTraces.
        # Syncthing's /metrics needs its GUI API key. The key lives in sops
        # (metrics/syncthing_api_key) and is passed via LoadCredential; VM accepts
        # Bearer auth and reads bearer_token_file, so no secret enters the Nix store.
        {
          job_name = "syncthing";
          scrape_interval = "60s";
          bearer_token_file = "/run/credentials/victoriametrics.service/syncthing-api-key";
          static_configs = [
            {
              targets = [ "127.0.0.1:8384" ];
              labels.service = "syncthing";
            }
          ];
        }
        {
          job_name = "local-services";
          scrape_interval = "60s";
          static_configs = [
            {
              targets = [ "127.0.0.1:2345" ];
              labels.service = "grafana";
            }
            {
              targets = [ "127.0.0.1:7474" ];
              labels.service = "grain";
            }
            {
              targets = [ "127.0.0.1:9428" ];
              labels.service = "victorialogs";
            }
            {
              targets = [ "127.0.0.1:10428" ];
              labels.service = "victoriatraces";
            }
          ];
        }
      ];
    };
  };
  services.prometheus.exporters.node = {
    enable = true;
    enabledCollectors = [ "systemd" ];
  };

  # On-demand 2026-10-01 (with grafana): manual start only, see
  # grafana-dash.nix for the start command. node-exporter stays always-on
  # (tiny, and the builder-health-check timer uses :9100 too).
  systemd.services.victoriametrics = {
    wantedBy = lib.mkForce [ ];
    # DynamicUser=true: VM cannot own a sops secret file directly, so root
    # passes it as a systemd credential readable inside the service sandbox.
    serviceConfig.LoadCredential = "syncthing-api-key:${
      config.sops.secrets."metrics/syncthing_api_key".path
    }";
  };
  sops.secrets."metrics/syncthing_api_key" = { };
  systemd.services.builder-rotator-adapter = {
    description = "Republish builder rotator proxy JSON as Prometheus metrics (127.0.0.1:9116)";
    # On-demand 2026-10-01 (with grafana): manual start only, see
    # grafana-dash.nix for the start command.
    wantedBy = lib.mkForce [ ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "simple";
      # -s/-E: no user site-packages, no PYTHON* env influence. The script needs
      # no writable directory (stdlib is precompiled read-only in the store), so
      # ProtectSystem=strict costs it nothing.
      ExecStart = "${pkgs.python3}/bin/python3 -s -E ${rotatorAdapter}";
      Restart = "on-failure";
      RestartSec = "5s";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      # AF_UNIX stays allowed: getaddrinfo may reach nscd's socket even for a
      # literal IP target.
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
      ];
    };
  };

  # Gated on modules.nix-builder-client.monitor (added 2026-10-02). The
  # builder c2r19s1/100.64.0.18 is offline in Tailscale, so this oneshot could
  # not pass even in principle: it failed every 5 min, held the system at
  # `degraded` permanently, and made `systemctl --failed` useless as a signal.
  # The check itself is sound — it is the *expectation* that was wrong while
  # the builder is undeployed (bd my-little-flake-s1g8.5).
  systemd.services.builder-health-check = lib.mkIf config.modules.nix-builder-client.monitor {
    description = "Check builder node-exporter :9100 and rotator proxy :8000 reachability";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    onFailure = [ "failure-notification@%n.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${builderHealthCheck}/bin/builder-health-check";
      TimeoutStartSec = "60s";
    };
  };

  systemd.timers.builder-health-check = lib.mkIf config.modules.nix-builder-client.monitor {
    description = "Poll builder endpoints every 5 minutes";
    wantedBy = [ "timers.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    timerConfig = {
      OnBootSec = "3min";
      OnUnitActiveSec = "5min";
      RandomizedDelaySec = "30s";
      AccuracySec = "30s";
      Persistent = true;
    };
  };
}
