# dashy.nix — personal services dashboard (Dashy static build via nginx)
{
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
        theme = "liquid-glass";
        dayTheme = "liquid-glass";
        nightTheme = "liquid-glass";
        startingView = "home";
        defaultOpeningMethod = "newtab";
        layout = "masonry";
        iconSize = "large";
        language = "en";
        enableFontAwesome = true;
        enableMaterialDesignIcons = false;
        customColors."liquid-glass" = {
          primary = "#b187f5";
          background = "#0b0e1a";
          background-darker = "#060913";
          foreground = "#e8e9f3";
        };
        customCss = ''
          #dashy {
            background-image:
              radial-gradient(1200px 600px at 85% -10%, #3b2a63 0%, transparent 60%),
              linear-gradient(160deg, #0b0e1a 0%, #101426 55%, #060913 100%);
            background-attachment: fixed;
          }
          .item-group-container { --col-count: 8 !important; max-width: 95% !important; }
          .item { transition: transform .18s ease, box-shadow .18s ease; backdrop-filter: blur(8px); }
          .item:hover { transform: translateY(-3px); box-shadow: 0 10px 28px rgba(0,0,0,.45); }
          .clock p.time { font-size: 3rem !important; }
        '';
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
          hideHeading = true;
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
          icon = "si-grafana";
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
              icon = "si-grafana";
              statusCheck = true;
            }
            {
              title = "Metrics";
              description = "VictoriaMetrics VMUI :8428";
              url = "http://100.64.0.12:8428/select/0/vmui";
              icon = "si-prometheus";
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
          icon = "si-syncthing";
          displayData = {
            cols = 1;
            rows = 1;
          };
          items = [
            {
              title = "Syncthing";
              description = "File sync :8384";
              url = "http://localhost:8384";
              icon = "si-syncthing";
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
          icon = "si-nixos";
          displayData = {
            cols = 1;
            rows = 1;
          };
          items = [
            {
              title = "NixOS opts";
              description = "search.nixos.org options";
              url = "https://search.nixos.org/options";
              icon = "si-nixos";
              statusCheck = false;
            }
            {
              title = "Nixpkgs";
              description = "search.nixos.org packages";
              url = "https://search.nixos.org/packages";
              icon = "si-nixos";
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
