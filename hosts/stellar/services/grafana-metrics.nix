# victoriametrics.nix
{
  config,
  pkgs,
  systemSettings,
  userSettings,
  ...
}:

{
  # Default port: 8428
  services.victoriametrics = {
    enable = true;

    # VM ingests its own metrics internally via self-scrape (bypasses HTTP auth,
    # produces job="victoriametrics" series). The old HTTP scrape job ("victoriametrics")
    # and the copy-paste "btrfs" job (both targeted the same /metrics URL) are removed.
    extraOptions = [
      "-selfScrapeInterval=30s"
      "-selfScrapeJob=victoriametrics"
      "-selfScrapeInstance=localhost:8428"
      "-memory.allowedPercent=40"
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
      ];
    };
  };
  services.prometheus.exporters.node.enable = true;
}
