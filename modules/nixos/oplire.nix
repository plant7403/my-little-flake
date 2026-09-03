{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.modules.oplire;
  # Extract port number from "host:port" for firewall helper.
  portFromListen =
    listen:
    let
      m = builtins.match ".*:([0-9]+)$" listen;
    in
    if m == null then null else lib.toInt (builtins.head m);
in
{
  options.modules.oplire = {
    enable = mkEnableOption "oplire - OpenCode Limit Reset + Anthropic Proxy Bridge";

    package = mkPackageOption pkgs "oplire" { };

    daemon = {
      enable = mkEnableOption "oplire daemon systemd service (Anthropic Proxy Bridge)";

      listen = mkOption {
        type = types.str;
        default = "127.0.0.1:8080";
        example = "127.0.0.1:8080";
        description = ''
          Address for the proxy to listen on. Passed as `oplire daemon --listen`.
        '';
      };

      upstream = mkOption {
        type = types.str;
        default = "http://localhost:3000";
        example = "http://localhost:3000";
        description = ''
          OpenCode Zen API base URL. Passed as `oplire daemon --upstream`.
        '';
      };

      apiKey = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "oplire-proxy-key";
        description = ''
          Optional API key forwarded as `oplire daemon --api-key`.
          For secrets prefer `apiKeyFile` or set `systemd.services.oplire-daemon.serviceConfig.EnvironmentFile` manually.
        '';
      };

      apiKeyFile = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = "/run/secrets/oplire-api-key";
        description = ''
          Path to a file containing the API key. If set, the service wraps
          `oplire daemon` to read the key at runtime and pass `--api-key`.
          Mutually exclusive with `apiKey`.
        '';
      };

      maxRetries = mkOption {
        type = types.ints.unsigned;
        default = 3;
        description = "Maximum retry attempts after WARP reset. Passed as `--max-retries`.";
      };

      warpDelay = mkOption {
        type = types.ints.unsigned;
        default = 5000;
        description = "Delay between WARP reset steps in milliseconds. Passed as `--warp-delay`.";
      };

      verbose = mkOption {
        type = types.bool;
        default = false;
        description = "Pass `--verbose` to the daemon.";
      };

      openFirewall = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether to open the firewall for the daemon's listen port (extracted from `listen`).
          Only works when the listen address contains a numeric port.
          Keep false — both :3000 and :8080 are loopback-only by decision, do not expose.
        '';
      };

      extraArgs = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "--verbose" ];
        description = "Extra arguments appended verbatim to ExecStart.";
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      # oplire binary + its runtime dependencies colocated near the package definition
      # pkgs/oplire/default.nix handles build deps: rustPlatform, pkg-config, openssl
      #
      # NOTE (2026-09-02, opencode 1.18.21 / oplire 2.4.0):
      # `oplire models --upstream http://localhost:3000` fails with
      # "Failed to parse response: error decoding response body" because opencode serve
      # answers model-ish paths with the HTML web UI (verified: GET :3000/v1/models returns
      # 200 text/html).  The proxy path works: `curl 127.0.0.1:8080/v1/models` lists the
      # 5 free models; raw provider JSON is at `:3000/config/providers`.
      # Upstream fix belongs to oplire, not this module.
      environment.systemPackages = with pkgs; [
        cfg.package # our custom package pkgs/oplire (2.4.0)
        cloudflare-warp # runtime opt-depends for WARP reset (warp-cli)
      ];

      # Persist warp registration across impermanence reboots
      environment.persistence."/persist".directories = optionals config.modules.impermanence.enable [
        "/var/lib/cloudflare-warp"
      ];

      assertions = [
        {
          assertion = !(cfg.daemon.apiKey != null && cfg.daemon.apiKeyFile != null);
          message = "modules.oplire.daemon.apiKey and apiKeyFile are mutually exclusive";
        }
      ];

      # Compat alias: allow `systemctl status warp-svc` to resolve to cloudflare-warp
      # Upstream docs / oplire logs mention warp-svc; NixOS unit is cloudflare-warp
      systemd.services.cloudflare-warp.aliases = [ "warp-svc.service" ];
    }

    (mkIf cfg.daemon.enable {
      # Firewall: optionally open the port extracted from listen (e.g. 127.0.0.1:8080 -> 8080).
      networking.firewall.allowedTCPPorts = mkIf cfg.daemon.openFirewall (
        let
          p = portFromListen cfg.daemon.listen;
        in
        optionals (p != null) [ p ]
      );

      # NOTE: this is a system-level unit so it cannot `After=` the home-manager user unit
      # `opencode-web.service`. The boot window where :3000 is absent is covered by
      # `--max-retries`, `Restart=on-failure` / `RestartSec=5s` on this side plus
      # `Restart=always` on opencode-web, and by user linger (hosts/common/users/inti.nix:
      # linger=true) which keeps the HM session alive across reboots.
      systemd.services.oplire-daemon =
        let
          baseArgs = [
            "daemon"
            "--listen"
            cfg.daemon.listen
            "--upstream"
            cfg.daemon.upstream
            "--max-retries"
            (toString cfg.daemon.maxRetries)
            "--warp-delay"
            (toString cfg.daemon.warpDelay)
          ]
          ++ optionals cfg.daemon.verbose [ "--verbose" ]
          ++ optionals (cfg.daemon.apiKey != null) [
            "--api-key"
            cfg.daemon.apiKey
          ]
          ++ cfg.daemon.extraArgs;

          # Wrapper that injects --api-key from a file at runtime (for sops-nix).
          # oplire has no native --api-key-file, so we read the file in the wrapper.
          wrappedExec =
            if cfg.daemon.apiKeyFile == null then
              "${getExe cfg.package} ${escapeShellArgs baseArgs}"
            else
              let
                wrapper = pkgs.writeShellScript "oplire-daemon-wrapper" ''
                  set -euo pipefail
                  key="$(cat ${escapeShellArg cfg.daemon.apiKeyFile})"
                  # Trim trailing newline (cat keeps it, extra newline is harmless but strip for cleanliness)
                  key="''${key%%$'\n'}"
                  exec ${getExe cfg.package} ${escapeShellArgs baseArgs} --api-key "$key"
                '';
              in
              "${wrapper}";
        in
        {
          description = "oplire daemon - Anthropic Proxy Bridge (WARP auto-reset)";
          documentation = [ "https://github.com/BerkeOruc/oplire" ];
          after = [
            "network.target"
            "cloudflare-warp.service"
          ];
          wants = [ "cloudflare-warp.service" ];
          wantedBy = [ "multi-user.target" ];

          # Ensure warp-cli + systemctl + sudo are on PATH for the resolver.
          # The resolver shells out to `warp-cli` and `sudo sh -c "systemctl ..."` /
          # `sudo sh -c "rm -rf /var/lib/cloudflare-warp/*"`.
          # Running as root makes `sudo -n` succeed without extra sudoers rules.
          path = with pkgs; [
            cloudflare-warp
            systemd
            sudo
            bash
            coreutils
          ];

          serviceConfig = {
            Type = "simple";
            ExecStart = wrappedExec;
            Restart = "on-failure";
            RestartSec = "5s";

            # Must run as root: the WARP resolver needs `systemctl stop/start cloudflare-warp`
            # and `rm -rf /var/lib/cloudflare-warp/*`. As root, `sudo -n` in
            # src/warp/resolver.rs succeeds without password.
            # Upstream hardcodes warp-svc.service; we patch pkgs/oplire to use cloudflare-warp.service
            # and also provide a warp-svc alias for compat.
            User = "root";
            Group = "root";

            # Hardening (keep permissive enough for warp resets; tighten if desired):
            # PrivateTmp = true;
            # ProtectSystem = "strict";
            # ProtectHome = true;

            # Logging: oplire uses `tracing` -> respects RUST_LOG
            Environment = "RUST_LOG=info";
          };
        };
    })
  ]);
}
