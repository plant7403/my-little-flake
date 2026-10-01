# dashy.nix — personal services dashboard (Dashy static build via nginx)
{
  config,
  pkgs,
  systemSettings,
  userSettings,
  ...
}:

{
  services.dashy = {
    enable = true;
    virtualHost = {
      enableNginx = true;
      domain = "dashy.local";
    };
    settings = {
      pageInfo = {
        title = "stellar";
        description = "Personal dashboard — stellar services (tailnet + local)";
        favicon = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/svg/nixos.svg";
        navLinks = [
          {
            title = "Grafana";
            path = "http://100.64.0.12:2345";
          }
          {
            title = "Metrics";
            path = "http://100.64.0.12:8428/select/0/vmui";
          }
          {
            title = "Logs";
            path = "http://100.64.0.12:9428/select/vmui";
          }
        ];
        footer = "stellar · tailnet + localhost · static build (config via Nix, not UI)";
      };
      appConfig = {
        theme = "thebe";
        dayTheme = "material";
        nightTheme = "thebe";
        startingView = "home";
        defaultOpeningMethod = "newtab";
        layout = "auto";
        iconSize = "medium";
        language = "en";
        enableFontAwesome = true;
        enableMaterialDesignIcons = false;
        # Client-side fetch dots; 0 = check once on load (fast, no polling).
        statusCheck = true;
        statusCheckInterval = 0;
        webSearch = {
          disableWebSearch = false;
          searchEngine = "duckduckgo";
          openingMethod = "newtab";
          searchBangs = {
            "/n" = "https://search.nixos.org/options?query=";
            "/p" = "https://search.nixos.org/packages?query=";
            "/h" = "https://nix-community.github.io/home-manager/options.html#opt-";
            "/g" = "https://github.com/search?q=";
            "/d" = "https://dashy.to/docs/";
          };
        };
        hideComponents = {
          hideHeading = false;
          hideNav = false;
          hideSearch = true;
          hideSettings = false;
        };
        # Static build: config comes from Nix; block UI writes + noise.
        preventWriteToDisk = true;
        disableUpdateChecks = true;
        enableServiceWorker = false;
        disableSmartSort = false;
        disableContextMenu = false;
      };
      sections = [
        {
          name = "Monitoring";
          icon = "fas fa-chart-line";
          displayData = {
            cols = 2;
            rows = 1;
            collapsed = false;
          };
          widgets = [
            {
              type = "clock";
              options = {
                timeZone = "Europe/Madrid";
                timeFormat = 24;
                dateFormat = 1;
              };
            }
          ];
          items = [
            {
              title = "Grafana";
              description = "Dashboards (VictoriaMetrics + VictoriaLogs) :2345";
              url = "http://100.64.0.12:2345";
              icon = "fas fa-chart-line";
              statusCheck = true;
            }
            {
              title = "Metrics";
              description = "VictoriaMetrics VMUI :8428";
              url = "http://100.64.0.12:8428/select/0/vmui";
              icon = "fas fa-database";
              statusCheck = true;
            }
            {
              title = "Logs";
              description = "VictoriaLogs VMUI :9428";
              url = "http://100.64.0.12:9428/select/vmui";
              icon = "fas fa-file-alt";
              statusCheck = true;
            }
            {
              title = "Node stats";
              description = "node-exporter raw metrics :9100";
              url = "http://100.64.0.12:9100/metrics";
              icon = "fas fa-microchip";
              statusCheck = true;
            }
          ];
        }
        {
          name = "Services";
          icon = "fas fa-server";
          displayData = {
            cols = 1;
            rows = 1;
          };
          items = [
            {
              title = "Syncthing";
              description = "File sync :8384";
              url = "http://localhost:8384";
              icon = "fas fa-sync";
              statusCheck = true;
            }
            {
              title = "Opencode";
              description = "Local assistant :3000";
              url = "http://localhost:3000";
              icon = "fas fa-terminal";
              statusCheck = true;
            }
            {
              title = "Rotator API";
              description = "ip-rotator proxy models :8000";
              url = "http://localhost:8000/v1/models";
              icon = "fas fa-shuffle";
              statusCheck = false;
            }
          ];
        }
        {
          name = "NixOS refs";
          icon = "fas fa-book";
          displayData = {
            cols = 1;
            rows = 1;
          };
          items = [
            {
              title = "NixOS opts";
              description = "search.nixos.org options";
              url = "https://search.nixos.org/options";
              icon = "fas fa-cog";
              statusCheck = false;
            }
            {
              title = "Nixpkgs";
              description = "search.nixos.org packages";
              url = "https://search.nixos.org/packages";
              icon = "fas fa-box";
              statusCheck = false;
            }
            {
              title = "Home opts";
              description = "home-manager options";
              url = "https://nix-community.github.io/home-manager/options.html";
              icon = "fas fa-home";
              statusCheck = false;
            }
            {
              title = "Dashy docs";
              description = "Dashy configuring reference";
              url = "https://dashy.to/docs/configuring";
              icon = "fas fa-question-circle";
              statusCheck = false;
            }
          ];
        }
      ];
    };
  };

  # Answer the tailnet IP too: unknown-Host requests (http://100.64.0.12/)
  # land on the default :80 vhost. Named traffic (inti.wtf, ACME http-01)
  # still routes by server_name, so this hijacks nothing.
  services.nginx.virtualHosts."dashy.local".default = true;
  # dashy.local resolves locally; nginx serves Dashy on port 80.
  networking.extraHosts = ''
    127.0.0.1 dashy.local
  '';
}
