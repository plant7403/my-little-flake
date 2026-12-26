# grafana.nix
{
  config,
  pkgs,
  lib,
  ...
}:

{
  services.grafana = {
    enable = true;
    settings = {
      server = {
        # 0.0.0.0 for the tailnet (jitz): :2345 is NOT in allowedTCPPorts,
        # so LAN stays blocked and only localhost + trusted tailscale0 reach it.
        http_addr = "0.0.0.0";
        http_port = 2345; # default: 3000
        enable_gzip = true;
      };
      security.admin_email = "me@uwuu.space";
      security.secret_key = "$__file{${config.sops.secrets."metrics/grafana".path}}";
      analytics.reporting_enabled = false;
    };

    provision = {
      dashboards.settings.providers = [
        {
          name = "Overview";
          options.path = "/var/lib/grafana-dashboards";
        }
      ];

      datasources.settings = {
        apiVersion = 1;
        datasources = [
          {
            name = "VictoriaMetrics";
            # Pinned uid: vendored dashboards reference this uid directly.
            uid = "victoriametrics";
            type = "victoriametrics-metrics-datasource";
            access = "proxy";
            url = "http://127.0.0.1:8428";
            isDefault = true;
          }

          {
            name = "VictoriaLogs";
            uid = "victorialogs";
            type = "victoriametrics-logs-datasource";
            access = "proxy";
            url = "http://127.0.0.1:9428";
            isDefault = false;
          }

          {
            name = "VictoriaTraces";
            uid = "victoriatraces";
            type = "jaeger";
            access = "proxy";
            url = "http://127.0.0.1:10428/select/jaeger";
            isDefault = false;
          }
        ];
      };
    };

    declarativePlugins = with pkgs.grafanaPlugins; [
      victoriametrics-metrics-datasource
      victoriametrics-logs-datasource
      jaeger
    ];
  };

  # Crash-loop guardrails (my-little-flake-nkoj): a broken provisioning
  # config must fail sticky and loud, not hot-restart every ~10s and spam
  # failure-notify. RestartSec slows the cycle; StartLimit stops it after
  # 5 failures in 5 minutes so the failure stays visible instead of
  # scrolling the journal at 96k lines/boot.
  # On-demand 2026-10-01 (slim-the-build): no auto-start. Grafana needs
  # victoriametrics + victorialogs for data; victoriatraces is optional.
  # Start everything with:
  #   sudo systemctl start victorialogs systemd-journal-upload victoriametrics victoriatraces builder-rotator-adapter grafana
  # Stop with: sudo systemctl stop grafana builder-rotator-adapter victoriatraces victoriametrics systemd-journal-upload victorialogs
  systemd.services.grafana = {
    wantedBy = lib.mkForce [ ];
    unitConfig = {
      StartLimitIntervalSec = 300;
      StartLimitBurst = 5;
    };
    serviceConfig = {
      RestartSec = "30s";
    };
  };
  # metrics/grafana feeds security.secret_key above. Grafana runs as the
  # `grafana` user (systemd User=grafana, uid 196), so the secret must be
  # owned by grafana — default sops-nix perms are 0400 root and unreadable.
  sops.secrets."metrics/grafana" = {
    owner = "grafana";
    mode = "0400";
  };

  # Provision dashboards: vendored dashboards (dashboards/)
  system.activationScripts.grafana-dashboards = lib.stringAfter [ "var" ] ''
    mkdir -p /var/lib/grafana-dashboards
    rm -f /var/lib/grafana-dashboards/*.json
    cp ${./dashboards}/*.json /var/lib/grafana-dashboards/
    chown -R grafana:grafana /var/lib/grafana-dashboards
  '';
}
