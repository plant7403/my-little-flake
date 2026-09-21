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
  # NOTE (wyd9 decision 2026-09-19, document-stay): the upstream fork rebranded
  # to foplire (disroot, native-backend), but this flake intentionally stays on
  # upstream plant7403/oplire rev + local patches (see pkgs/oplire). All
  # pname/binary/unit/option/secret/provider names stay `oplire/*` until an
  # owner-ordered migration. Do not rename piecemeal.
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
           HEALTH (u0sl 2026-09-21): GET /v1/models is NOT a health signal —
           upstream answers 200 with a static fallback on any upstream error
           (src/proxy/handlers.rs). The only honest probe is a tiny
           POST /v1/messages round-trip (see the -zen wrappers + watchdog).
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

    watch = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Clockwork watchdog (user timer): probes the proxy pool, scans TUI
          logs for rate-limit errors, and fires the blessed oplire-reset with
          cooldown + rotation verification + notification. Covers what the
          daemon cannot see (direct Console traffic) without churning healthy
          identities. Drill: systemctl --user set-environment DRY_RUN=1, then
          systemctl start --user oplire-quota-watch, read its journal, then
          set-environment DRY_RUN= (plain env prefix does NOT reach the unit).
        '';
      };

      interval = mkOption {
        type = types.str;
        default = "5min";
        example = "5min";
        description = "systemd OnUnitActiveSec interval for the watchdog timer.";
      };

      cooldownSec = mkOption {
        type = types.ints.unsigned;
        default = 1800;
        description = "Minimum seconds between automatic blessed resets.";
      };

      reconnectCooldownSec = mkOption {
        type = types.ints.unsigned;
        default = 600;
        description = "Separate Tier-1 cooldown, own state file.";
      };

      probeModel = mkOption {
        type = types.str;
        default = "big-pickle";
        description = "Proxy model used for the health probe (tiny max_tokens).";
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

      systemd.services.oplire-reconnect =
        let
          reconnectScript = pkgs.writeShellScript "oplire-reconnect" ''
            set -euo pipefail
            echo "[oplire-reconnect] restarting cloudflare-warp..."
            ${pkgs.systemd}/bin/systemctl restart cloudflare-warp
            sleep 3
            echo "[oplire-reconnect] connecting..."
            ${pkgs.cloudflare-warp}/bin/warp-cli --accept-tos connect
            sleep 2
            echo "[oplire-reconnect] restarting oplire-daemon..."
            ${pkgs.systemd}/bin/systemctl restart oplire-daemon
            sleep 2
            echo "[oplire-reconnect] done:"
            ${pkgs.cloudflare-warp}/bin/warp-cli --accept-tos status || true
          '';
        in
        {
          description = "oplire WARP reconnect (root, no identity rotation)";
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
            ExecStart = "${reconnectScript}";
            TimeoutStartSec = "90s";
            User = "root";
            Group = "root";
            StandardOutput = "journal";
            StandardError = "journal";
            SyslogIdentifier = "oplire-reconnect";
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
            {
              command = "/run/current-system/sw/bin/systemctl start oplire-reconnect";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];
    })

    # Clockwork watchdog: the daemon auto-resets what IT sees (429/quota
    # bodies on :8080, quota-trigger.patch, live). This timer covers what it
    # cannot see — direct Console traffic in the TUI — by watching the
    # opencode error log for rate-limit markers and probing the proxy pool.
    # Three tiers (decision table: .omo/evidence/1ku/decision-table.md):
    #  - Tier-0: proxy probe 200 + no daemon give-up -> notify only, NEVER
    #    fire (r6g pool separation: TUI 429s + poison lines alone mean nothing).
    #  - Tier-1: proxy probe failing + no give-up + reconnect cooldown (600s,
    #    own last-reconnect-epoch) expired -> fire ONE safe oplire-reconnect
    #    (no identity rotation), verify Device ID SAME + probe 200, notify.
    #  - Tier-2: give-up logged OR proxy still failing after a recent Tier-1
    #    reconnect -> existing destructive oplire-reset path with its own
    #    1800s last-reset-epoch (never written by the reconnect path).
    # Runs as inti so the scoped NOPASSWD reset rule applies. State lives in
    # $XDG_RUNTIME_DIR (fresh cooldown each boot). DRY_RUN=1 logs decisions
    # without firing (drill mode).
    (mkIf (cfg.daemon.enable && cfg.watch.enable) {
      systemd.user.services.oplire-quota-watch =
        let
          watchScript = pkgs.writeShellScript "oplire-quota-watch" ''
            set -uo pipefail
            PROBE_URL="http://${cfg.daemon.listen}/v1/messages"
            MODEL="${cfg.watch.probeModel}"
            COOLDOWN=${toString cfg.watch.cooldownSec}
            RECONNECT_COOLDOWN=${toString cfg.watch.reconnectCooldownSec}
            STATE_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/oplire-quota-watch"
            mkdir -p "$STATE_DIR"
            OFFSET_F="$STATE_DIR/opencode-log.offset"
            COOLDOWN_F="$STATE_DIR/last-reset-epoch"
            RECONNECT_F="$STATE_DIR/last-reconnect-epoch"
            DRY_RUN="''${DRY_RUN:-0}"
            now=$(date +%s)
            # Setuid sudo: the service PATH resolves bare `sudo` to the neutered
            # nix-store copy (never setuid-root); the wrapper is the real binary.
            SUDO=/run/wrappers/bin/sudo

            log() { echo "[oplire-quota-watch] $*"; }
            notify() {
              log "$1: $2";
              if command -v notify-send >/dev/null 2>&1; then
                notify-send -a "oplire-quota-watch" "$1" "$2" || true
              fi
            }

            # --- 1. new TUI errors since last run (offset-based) ---
            # tui_new: direct-Console limit markers — classic 429 shapes
            # ("Rate limit exceeded", "Free usage exceeded") PLUS the 2026-09-18
            # TUI-only gate ("free tier can only be used from within OpenCode",
            # bd my-little-flake-tvem) and generic variants ("free tier",
            # "usage exceeded", "Too Many Requests"). Bare "429" is deliberately
            # NOT matched (token counts like input_tokens=2429 false-positive).
            # tui_poison: poisoned-session markers (my-little-flake-57n F3b).
            # Both scans drop `evaluated permission=` lines first: the TUI logs
            # its own permission evaluations, so our diagnostic greps echoing a
            # pattern would otherwise self-count (false signal 2026-09-18).
            LOGF="$HOME/.local/share/opencode/log/opencode.log"
            tui_new=0
            tui_poison=0
            if [ -f "$LOGF" ]; then
              size=$(stat -c%s "$LOGF")
              off=0
              [ -f "$OFFSET_F" ] && off=$(cat "$OFFSET_F")
              case "$off" in ""|*[!0-9]*) off=0 ;; esac
              [ "$size" -lt "$off" ] && off=0
              # bound the scan window so a huge backlog can't stall the timer
              if [ $((size - off)) -gt 4194304 ]; then off=$((size - 4194304)); fi
              if [ "$size" -gt "$off" ]; then
                tui_new=$(tail -c +$((off + 1)) "$LOGF" | grep -a -v -F "evaluated permission=" | grep -a -i -c -F -e "Rate limit exceeded" -e "Free usage exceeded" -e "free tier can only be used from within OpenCode" -e "free tier" -e "usage exceeded" -e "Too Many Requests" || true)
                tui_poison=$(tail -c +$((off + 1)) "$LOGF" | grep -a -v -F "evaluated permission=" | grep -a -i -c -F -e "encrypted_content" -e "not issued to this caller" -e "not valid JSON" || true)
              fi
              echo "$size" > "$OFFSET_F"
            fi

            # --- 2. proxy pool probe (tiny, own pool) ---
            code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 120 -X POST "$PROBE_URL" \
              -H 'Content-Type: application/json' \
              -d "{\"model\":\"$MODEL\",\"max_tokens\":8,\"messages\":[{\"role\":\"user\",\"content\":\"PONG\"}]}" || echo "000")
            proxy_ok=0
            [ "$code" = "200" ] && proxy_ok=1

            # --- 3. daemon give-up markers (best effort; needs journal access) ---
            giveup=0
            if journalctl -u oplire-daemon --since "10 min ago" 2>/dev/null | grep -q -E "Rate limit exceeded after WARP resets|WARP reset failed"; then
              giveup=1
            fi

            log "tui_errors=$tui_new tui_poison=$tui_poison proxy_http=$code giveup=$giveup"

            last=0
            [ -f "$COOLDOWN_F" ] && last=$(cat "$COOLDOWN_F")
            case "$last" in ""|*[!0-9]*) last=0 ;; esac
            cooling=0
            [ $((now - last)) -lt "$COOLDOWN" ] && cooling=1

            last_r=0
            [ -f "$RECONNECT_F" ] && last_r=$(cat "$RECONNECT_F")
            case "$last_r" in ""|*[!0-9]*) last_r=0 ;; esac
            cooling_r=0
            [ $((now - last_r)) -lt "$RECONNECT_COOLDOWN" ] && cooling_r=1

            # --- 4. Tier-1: safe reconnect (proxy down, no give-up, cooldown expired) ---
            # A first proxy failure always lands here; this path never touches
            # last-reset-epoch. Tier-0 (proxy_ok=1 + giveup=0) skips this and
            # Tier-2 entirely and falls through to the notify-only tail.
            if [ "$proxy_ok" = "0" ] && [ "$giveup" = "0" ] && [ "$cooling_r" = "0" ]; then
              if [ "$DRY_RUN" = "1" ]; then
                log "DRY_RUN: would fire oplire-reconnect (proxy probe HTTP $code)"
                exit 0
              fi
              pre_id=$(warp-cli registration show 2>/dev/null | grep -i "device" | head -n 1 || echo "unknown-pre")
              echo "$now" > "$RECONNECT_F"
              # Same sudo-stderr capture pattern as the reset path (F3a).
              if sudo_err=$($SUDO -n /run/current-system/sw/bin/systemctl start oplire-reconnect 2>&1); then
                sleep 5
                post_id=$(warp-cli registration show 2>/dev/null | grep -i "device" | head -n 1 || echo "unknown-post")
                code2=$(curl -s -o /dev/null -w '%{http_code}' --max-time 120 -X POST "$PROBE_URL" \
                  -H 'Content-Type: application/json' \
                  -d "{\"model\":\"$MODEL\",\"max_tokens\":8,\"messages\":[{\"role\":\"user\",\"content\":\"PONG\"}]}" || echo "000")
                log "tier1 verify raw: pre_id='$pre_id' post_id='$post_id' probe=$code2"
                if [ "$pre_id" = "$post_id" ] && [ "$code2" = "200" ]; then
                  notify "oplire quota watch" "reconnect ok, proxy 200, identity unchanged (proxy probe HTTP $code). Pool healthy."
                else
                  notify "oplire quota watch" "reconnect fired but weak verify (same_identity=$([ "$pre_id" = "$post_id" ] && echo yes || echo no) probe=$code2). Escalates to reset path next tick if still failing."
                fi
              else
                notify "oplire quota watch" "FAILED to start oplire-reconnect (proxy probe HTTP $code): $sudo_err. Manual: sudo -n systemctl start oplire-reconnect"
              fi
              exit 0
            fi

            # --- 5. Tier-2: destructive reset escalation ---
            # giveup=1 directly, OR proxy still failing after a recent Tier-1
            # reconnect (reconnect cooldown active). Own 1800s last-reset-epoch.
            need_reset=0
            reason=""
            if [ "$giveup" = "1" ]; then need_reset=1; reason="daemon exhausted retries"; fi
            if [ "$proxy_ok" = "0" ] && [ "$cooling_r" = "1" ]; then need_reset=1; reason="proxy still failing after recent reconnect (probe HTTP $code)"; fi

            if [ "$need_reset" = "1" ]; then
              if [ "$cooling" = "1" ]; then
                notify "oplire quota watch" "still failing ($reason); cooldown active, no reset fired"
                exit 0
              fi
              if [ "$DRY_RUN" = "1" ]; then
                log "DRY_RUN: would fire oplire-reset ($reason)"
                exit 0
              fi
              pre_id=$(warp-cli registration show 2>/dev/null | grep -i "device" | head -n 1 || echo "unknown-pre")
              echo "$now" > "$COOLDOWN_F"
              # F3a: capture sudo stderr into the notify (ends the 6k3-class
              # mystery where the failure cause was unanswerable from logs).
              if sudo_err=$($SUDO -n /run/current-system/sw/bin/systemctl start oplire-reset 2>&1); then
                sleep 5
                post_id=$(warp-cli registration show 2>/dev/null | grep -i "device" | head -n 1 || echo "unknown-post")
                code2=$(curl -s -o /dev/null -w '%{http_code}' --max-time 120 -X POST "$PROBE_URL" \
                  -H 'Content-Type: application/json' \
                  -d "{\"model\":\"$MODEL\",\"max_tokens\":8,\"messages\":[{\"role\":\"user\",\"content\":\"PONG\"}]}" || echo "000")
                log "tier2 verify raw: pre_id='$pre_id' post_id='$post_id' probe=$code2"
                if [ "$pre_id" != "$post_id" ] && [ "$code2" = "200" ]; then
                  notify "oplire quota watch" "WARP rotated, proxy 200 ($reason). Pool healthy."
                else
                  notify "oplire quota watch" "reset fired but weak verify (rotated=$([ "$pre_id" != "$post_id" ] && echo yes || echo no) probe=$code2). See journal."
                fi
              else
                notify "oplire quota watch" "FAILED to start oplire-reset ($reason): $sudo_err. Manual: sudo -n systemctl start oplire-reset"
              fi
              exit 0
            fi

            # F3b: poisoned-session signal. A reset can't help here (session
            # state, not pool identity): tell the owner to start fresh and
            # salvage via sqlite instead of retrying/switching in-session.
            if [ "$tui_poison" -gt "0" ]; then
              notify "oplire quota watch" "$tui_poison poisoned-session error(s) (encrypted_content / not valid JSON): session likely poisoned — do NOT retry or switch models in-session; start a fresh session and salvage via sqlite (my-little-flake-57n F4). No reset fired."
            fi
            if [ "$tui_new" -gt "0" ] && [ "$proxy_ok" = "1" ]; then
              notify "oplire quota watch" "$tui_new Console limit error(s) (rate-limit or free-tier gate), proxy pool healthy: switch TUI to oplire/* picker, or run headless tasks via opencode-failover-run (auto-retries once on the oplire pool), until direct recovers (r6g). No reset fired: rotation cannot fix the direct leg."
            fi
            log "cycle done"
          '';
        in
        {
          description = "oplire quota watchdog (probe + TUI error scan + tiered reconnect/reset)";
          path = with pkgs; [
            curl
            cloudflare-warp
            sudo
            bash
            coreutils
            gnugrep
            libnotify
          ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${watchScript}";
            TimeoutStartSec = "6min";
          };
        };

      systemd.user.timers.oplire-quota-watch = {
        description = "oplire quota watchdog timer";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "5min";
          OnUnitActiveSec = cfg.watch.interval;
        };
      };
    })
  ]);
}
