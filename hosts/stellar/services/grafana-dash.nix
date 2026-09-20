# grafana.nix
{
  config,
  pkgs,
  systemSettings,
  userSettings,
  ...
}:

{
  services.grafana = {
    enable = true;
    settings = {
      server = {
        http_addr = "127.0.0.1";
        http_port = 2345; # default: 3000
        enable_gzip = true;
      };
      security.admin_email = "me@uwuu.space";
      security.secret_key = config.sops.secrets."metrics/grafana".path;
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
        ];
      };
    };

    declarativePlugins = with pkgs.grafanaPlugins; [
      victoriametrics-metrics-datasource
      victoriametrics-logs-datasource
    ];
  };
  sops.secrets."metrics/grafana" = { };

  # Provision dashboards: vendored dashboards (dashboards/) + opencode dashboard
  system.activationScripts.grafana-dashboards = ''
    mkdir -p /var/lib/grafana-dashboards
    cp ${./dashboards}/*.json /var/lib/grafana-dashboards/
    cp ${./opencode-dashboard.json} /var/lib/grafana-dashboards/opencode-dashboard.json
    chown grafana:grafana /var/lib/grafana-dashboards/*.json
  '';
}
