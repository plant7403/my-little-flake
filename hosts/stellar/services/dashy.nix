# dashy.nix — personal services dashboard (Dashy static build via nginx)
{
  pkgs,
  ...
}:
let
  ssBin = "${pkgs.iproute2}/bin/ss";
  psBin = "${pkgs.procps}/bin/ps";
  dashyPortsJson = pkgs.writeText "dashy-ports-json.py" ''
    #!/usr/bin/env python3
    """Regenerate /var/lib/dashy-status/ports.json from ss -tulnp."""
    import json, os, re, subprocess, sys, tempfile
    from datetime import datetime, timezone
    OUT = "/var/lib/dashy-status/ports.json"
    LINE = re.compile(r"^(tcp|udp)\s+(LISTEN|UNCONN)\s+(\d+)\s+(\d+)\s+(\S+)\s+(\S+)\s*(.*)$")
    USERS = re.compile(r'users:\(\((?:"?)([^",]+)(?:"?),')
    PID = re.compile(r"pid=(\d+)")
    def split_port(addr):
        m = re.match(r"^\[(.+)\]:(\d+)$", addr)
        if m: return m.group(1), m.group(2)
        if ":" in addr:
            h, p = addr.rsplit(":", 1); return h, p
        return addr, ""
    def scope(h):
        if h in ("0.0.0.0", "*", "[::]", "::"): return "public"
        if h in ("127.0.0.1", "[::1]", "::1", "localhost") or h.startswith("127."): return "localhost"
        if h.startswith("100.64."): return "tailnet"
        if h.startswith("192.168."): return "lan"
        return "other"
    def user_for(pid):
        if not pid: return ""
        try:
            return subprocess.check_output(["${psBin}", "-o", "user=", "-p", pid], text=True, timeout=3).strip()
        except Exception: return ""
    def main():
        raw = subprocess.check_output(["${ssBin}", "-tulnp"], text=True, timeout=15)
        items = []
        for line in raw.splitlines():
            m = LINE.match(line.strip())
            if not m: continue
            proto, state, _r, _s, local, _peer, rest = m.groups()
            host, port = split_port(local)
            name_m = USERS.search(rest)
            pid_m = PID.search(rest)
            proc = name_m.group(1) if name_m else ""
            pid = pid_m.group(1) if pid_m else ""
            items.append({
                "proto": proto, "addr": host, "port": int(port) if str(port).isdigit() else port,
                "proc": proc or (f"pid:{pid}" if pid else ""),
                "user": user_for(pid), "unit": "", "detail": state, "scope": scope(host),
            })
        items.sort(key=lambda i: (str(i["port"])))
        data = {"host": "stellar", "updated": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"), "items": items}
        os.makedirs(os.path.dirname(OUT), exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(OUT), suffix=".tmp")
        with os.fdopen(fd, "w") as f: json.dump(data, f)
        os.replace(tmp, OUT)
    if __name__ == "__main__": main()
  '';
in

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
          name = "System";
          icon = "fas fa-server";
          displayData = {
            cols = 1;
            rows = 1;
          };
          items = [
            {
              title = "Listening ports";
              description = "All TCP/UDP listeners on stellar";
              url = "http://dashy.local/dashy-status/ports.html";
              icon = "fas fa-network-wired";
              statusCheck = false;
            }
          ];
        }
        {
          name = "Prebuild cache";
          icon = "si-githubactions";
          displayData = {
            cols = 1;
            rows = 1;
          };
          items = [
            {
              title = "Prebuild status";
              description = "nix-build.yml on dev · where and why it stopped";
              url = "http://dashy.local/dashy-status/prebuild.html";
              icon = "fas fa-box";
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
  services.nginx.virtualHosts."dashy.local".locations."/dashy-status" = {
    root = "/home/inti/my-little-flake/hosts/stellar/services/dashy";
    tryFiles = "$uri $uri/ /index.html";
  };

  services.nginx.virtualHosts."dashy.local".locations."= /dashy-status/ports.json" = {
    root = "/var/lib/dashy-status";
    extraConfig = ''
      add_header Cache-Control "no-cache" always;
      rewrite ^ /ports.json break;
    '';
  };

  systemd.services.dashy-ports-json = {
    description = "Regenerate Dashy listening-ports snapshot";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "dashy-status";
      StateDirectoryMode = "0755";
      ExecStart = "${pkgs.python3}/bin/python3 ${dashyPortsJson}";
    };
  };

  systemd.timers.dashy-ports-json = {
    description = "Refresh Dashy listening-ports snapshot";
    wantedBy = [ "timers.target" ];
    after = [ "network-online.target" ];
    timerConfig = {
      OnBootSec = "10s";
      OnUnitActiveSec = "30s";
      Persistent = true;
      AccuracySec = "2s";
    };
  };

  # dashy.local resolves locally; nginx serves Dashy on port 80.
  networking.extraHosts = ''
    127.0.0.1 dashy.local
  '';
}
