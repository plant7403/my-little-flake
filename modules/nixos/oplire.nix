{
  config,
  lib,
  pkgs,
  utils,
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
          Loopback address for the proxy to listen on. Passed as `oplire daemon --listen`.
          Shared by local agents over loopback (claude via ANTHROPIC_BASE_URL,
          pi via the `my-opencode` registerProvider entry in
          ~/.pi/agent/extensions/extra-providers.ts, hermes via its named
          provider). Keep loopback; do not expose.

          NOTE (ccr decision 2026-09-11, option (b) loopback-trust): :8080 performs
          NO inbound client-key validation, by upstream design. plant7403/oplire
          never had any (`src/proxy/handlers.rs` ignores inbound headers at both
          21bc66a and 80f7ea5; no 401/Unauthorized strings in history), so there is
          no lost enforcement to restore — re-enforcing in the fork would invent a
          new auth semantic. Threat model is loopback-only (this listen address +
          firewall closed); any local process can already read the key file, so an
          inbound check would be theater. `--api-key` gates only the daemon→:3000
          leg. Evidence: .omo/evidence/opencode-free-limit-after-reboot/task-4-client-auth.md.
        '';
      };

      upstream = mkOption {
        type = types.str;
        default = "http://localhost:3000";
        example = "http://localhost:3000";
        description = ''
          Local opencode serve base URL. Passed as `oplire daemon --upstream`.
          MUST stay loopback (local-only design, no remote API).
        '';
      };

      apiKey = mkOption {
        type = types.nullOr types.str;
        default = null;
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
          The file is also exposed via systemd LoadCredential
          ($CREDENTIALS_DIRECTORY/oplire-api-key, root-only) and the wrapper
          prefers the credential path with fallback to this path.
          NOTE (90u): the binary now ALSO accepts OPLIRE_API_KEY from the
          environment (fork api-key-env.patch: clap `env` attr on
          Daemon/Proxy/Connect api_key). Prefer `apiKeyEnvFile` (sops
          template -> systemd EnvironmentFile) for a ps-clean daemon with
          no --api-key on any cmdline; apiKeyFile stays as the
          LoadCredential fallback source. When `apiKeyEnvFile` is set the
          wrapper is skipped and ExecStart runs the binary directly.
          NOTE (ccr decision 2026-09-11): this key is the daemon→upstream (:3000)
          credential, NOT a client gate — :8080 accepts any/no inbound client key
          by upstream design (loopback-trust, see `daemon.listen` note).
          Mutually exclusive with `apiKey`.
        '';
      };

      apiKeyEnvFile = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = "/run/secrets/oplire-daemon-env";
        description = ''
          Path to a KEY=value env file (e.g. a sops-nix template rendering
          `OPLIRE_API_KEY=...`) consumed via systemd EnvironmentFile.
          Requires the oplire binary built with the api-key-env fork patch
          (clap `env = "OPLIRE_API_KEY"` on Daemon/Proxy/Connect api_key).
          When set, ExecStart runs the binary directly with NO --api-key on
          the cmdline (ps-clean); the LoadCredential from `apiKeyFile` is
          kept as fallback availability. Mutually exclusive with `apiKey`
          (which would still place the key on the cmdline); combine with
          `apiKeyFile` to keep the credential fallback.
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

      backend = mkOption {
        type = types.enum [
          "native"
          "openai"
        ];
        default = "native";
        description = "Passed as oplire daemon --backend.";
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
        {
          assertion = !(cfg.daemon.apiKey != null && cfg.daemon.apiKeyEnvFile != null);
          message = "modules.oplire.daemon.apiKey and apiKeyEnvFile are mutually exclusive (apiKey would put the key back on the cmdline)";
        }
        {
          assertion =
            builtins.match "http://(localhost|127\\.0\\.0\\.1)(:[0-9]+)?(/.*)?" cfg.daemon.upstream != null;
          message = "modules.oplire.daemon.upstream MUST stay loopback (local-only, no remote API)";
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
            "--backend"
            cfg.daemon.backend
          ]
          ++ optionals cfg.daemon.verbose [ "--verbose" ]
          ++ optionals (cfg.daemon.apiKey != null) [
            "--api-key"
            cfg.daemon.apiKey
          ]
          ++ cfg.daemon.extraArgs;

          # Wrapper that injects --api-key from a file at runtime (for sops-nix).
          # Legacy path: used only when apiKeyEnvFile is null. oplire without
          # the api-key-env fork patch has no --api-key-file/env support, so
          # the exec'd child carries --api-key on its cmdline (visible in ps).
          # Prefer apiKeyEnvFile (EnvironmentFile, ps-clean). Either way,
          # prefer the systemd credential
          # ($CREDENTIALS_DIRECTORY/oplire-api-key via LoadCredential below,
          # root-only tmpfs) with fallback to the apiKeyFile path.
          wrappedExec =
            if cfg.daemon.apiKeyEnvFile != null then
              "${getExe cfg.package} ${utils.escapeSystemdExecArgs baseArgs}"
            else if cfg.daemon.apiKeyFile == null then
              "${getExe cfg.package} ${utils.escapeSystemdExecArgs baseArgs}"
            else
              let
                wrapper = pkgs.writeShellScript "oplire-daemon-wrapper" ''
                  set -euo pipefail
                  if [ -n "''${CREDENTIALS_DIRECTORY:-}" ] && [ -r "$CREDENTIALS_DIRECTORY/oplire-api-key" ]; then
                    key="$(cat "$CREDENTIALS_DIRECTORY/oplire-api-key")"
                  else
                    key="$(cat ${escapeShellArg cfg.daemon.apiKeyFile})"
                  fi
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
            TimeoutStartSec = "30s";
            TimeoutStopSec = "15s";

            # Must run as root: the WARP resolver needs `systemctl stop/start cloudflare-warp`
            # and `rm -rf /var/lib/cloudflare-warp/*`. As root, `sudo -n` in
            # src/warp/resolver.rs succeeds without password.
            # Upstream hardcodes warp-svc.service; we patch pkgs/oplire to use cloudflare-warp.service
            # and also provide a warp-svc alias for compat.
            # NoNewPrivileges stays false (default) so `sudo -n` keeps working.
            User = "root";
            Group = "root";
            UMask = "0027";

            # Secret handling: expose apiKeyFile via LoadCredential so the key
            # lives in a root-only credential dir at runtime instead of relying
            # solely on the /run/secrets path. The legacy wrapper prefers
            # $CREDENTIALS_DIRECTORY/oplire-api-key (falls back to apiKeyFile).
            # The ps-clean path (apiKeyEnvFile) feeds OPLIRE_API_KEY via
            # EnvironmentFile below; LoadCredential stays as fallback
            # availability either way.
            LoadCredential = optionals (cfg.daemon.apiKeyFile != null) [
              "oplire-api-key:${cfg.daemon.apiKeyFile}"
            ];

            # 90u ps-clean path: OPLIRE_API_KEY from the sops-template env
            # file (strict: unit fails to start if the file is absent, so a
            # missing key is loud, never a silent unauthenticated daemon).
            EnvironmentFile = optionals (cfg.daemon.apiKeyEnvFile != null) [
              cfg.daemon.apiKeyEnvFile
            ];

            # Resource limits for shared multi-agent proxy (claude/pi/hermes on :8080).
            MemoryMax = "512M";
            CPUQuota = "100%";
            TasksMax = 64;

            # Hardening compatible with warp reset (root + systemctl + warp-cli).
            PrivateTmp = true;
            ProtectHome = true;
            ProtectSystem = "strict";
            ReadWritePaths = [ "/var/lib/cloudflare-warp" ];
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_INET"
              "AF_INET6"
              "AF_NETLINK"
            ];
            SystemCallArchitectures = "native";

            # Logging: oplire uses `tracing` -> respects RUST_LOG.
            # SyslogIdentifier makes `journalctl -u oplire-daemon` / `-t oplire-daemon` reliable
            # (daemon previously produced zero journal entries, hiding auto-reset failures).
            StandardOutput = "journal";
            StandardError = "journal";
            SyslogIdentifier = "oplire-daemon";
            Environment = if cfg.daemon.verbose then "RUST_LOG=debug" else "RUST_LOG=info";
          };
        };

      # Root-run full WARP reset without granting inti broad NOPASSWD `sh -c`.
      # Upstream `oplire reset` shells out to `sudo -S sh -c "systemctl ..."` /
      # `sudo -S sh -c "rm -rf /var/lib/cloudflare-warp/*"` after a
      # `sudo -S -n -k -v` preflight, so as inti it fails (only NOPASSWD is
      # `systemctl start nixos-rebuild-agent`) and -- because every step uses
      # `let _ =` -- still prints "WARP tunnel reset complete!". `quick-reset`
      # is intentionally partial (no stop/rm/start) so it cannot rotate a pinned
      # registration either. Trigger this unit instead:
      #   sudo -n systemctl start oplire-reset
      #   journalctl -u oplire-reset --no-pager -e
      # Verify rotation via `warp-cli status` + `curl ifconfig.me` before/after.
      systemd.services.oplire-reset =
        let
          resetScript = pkgs.writeShellScript "oplire-reset" ''
            set -euo pipefail
            echo "[oplire-reset] disconnecting..."
            ${pkgs.cloudflare-warp}/bin/warp-cli --accept-tos disconnect || true
            sleep 1
            echo "[oplire-reset] stopping cloudflare-warp..."
            ${pkgs.systemd}/bin/systemctl stop cloudflare-warp
            sleep 1
            echo "[oplire-reset] clearing cache..."
            ${pkgs.coreutils}/bin/rm -rf /var/lib/cloudflare-warp/*
            sleep 1
            echo "[oplire-reset] starting cloudflare-warp..."
            ${pkgs.systemd}/bin/systemctl start cloudflare-warp
            sleep 3
            echo "[oplire-reset] re-registering..."
            ${pkgs.cloudflare-warp}/bin/warp-cli --accept-tos registration new
            sleep 1
            ${pkgs.cloudflare-warp}/bin/warp-cli --accept-tos connect
            echo "[oplire-reset] done:"
            ${pkgs.cloudflare-warp}/bin/warp-cli --accept-tos status || true
          '';
        in
        {
          description = "oplire full WARP reset (root, with sleeps + logging)";
          documentation = [ "https://github.com/BerkeOruc/oplire" ];
          after = [ "cloudflare-warp.service" ];
          path = with pkgs; [
            cloudflare-warp
            systemd
            coreutils
            bash
          ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${resetScript}";
            TimeoutStartSec = "90s";
            User = "root";
            Group = "root";
            StandardOutput = "journal";
            StandardError = "journal";
            SyslogIdentifier = "oplire-reset";
          };
        };

      # Scoped NOPASSWD: inti may only trigger the reset unit. Merges with the
      # passless rule (`systemctl start nixos-rebuild-agent`); no `sh -c` wildcard.
      security.sudo.extraRules = [
        {
          users = [ "inti" ];
          commands = [
            {
              command = "/run/current-system/sw/bin/systemctl start oplire-reset";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];
    })
  ]);
}
