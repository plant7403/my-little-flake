# Passless FIDO2 Software Authenticator
#
# Builds with TPM + agent features. TPM backend uses the portable mode
# with a recovery seed that must be provisioned once per host:
#
#   passless tpm provision --seed-stdin < /path/to/seed
#
# The seed can be stored encrypted via sops (see sops.secrets below).
# After provisioning, TPM-resident keys never leave the chip.
{
  lib,
  pkgs,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.passless;
in
{
  options.modules.passless = {
    enable = mkEnableOption "passless FIDO2 authenticator";
    backend = mkOption {
      type = types.enum [
        "pass"
        "tpm"
        "local"
      ];
      default = "tpm";
      description = "Storage backend for credentials";
    };
    tpm = {
      portable = mkOption {
        type = types.bool;
        default = true;
        description = "Enable portable TPM mode (recovery seed syncable across devices)";
      };
      tcti = mkOption {
        type = types.str;
        default = "device:/dev/tpmrm0";
        description = "TCTI specification for TPM communication";
      };
    };
    enableAgent = mkOption {
      type = types.bool;
      default = true;
      description = "Enable isolated agent mode (daemon runs as root)";
    };
  };

  config = mkIf cfg.enable (mkMerge [
    # --- Core setup: uhid module, fido group, udev rules, package ---
    {
      boot.kernelModules = [ "uhid" ];
      users.groups.fido = { };
      users.users.inti.extraGroups = [ "fido" ];
      services.udev.extraRules = ''
        KERNEL=="uhid", GROUP="fido", MODE="0660"
      '';
      environment.systemPackages = [ pkgs.passless ];
    }

    # --- TPM: tss group for /dev/tpmrm0 access ---
    (mkIf (cfg.backend == "tpm") {
      users.users.inti.extraGroups = [ "tss" ];
    })

    # --- Agent mode: root-level system service ---
    (mkIf cfg.enableAgent (
      let
        # Must match the provisioned backend (passless tpm provision for tpm).
        backendArgs = [
          "--verbose"
          "-t"
          cfg.backend
        ]
        ++ optionals (cfg.backend == "tpm") [
          "--tpm-path"
          "/var/lib/passless-agent"
          "--tpm-tcti"
          cfg.tpm.tcti
          "--tpm-portable"
          (boolToString cfg.tpm.portable)
        ];
        # Commit exactly what nix sees in the dirty tree (index + `add -u`) to branch
        # `edge`, via a temp index: real index, HEAD and worktree stay untouched.
        edgeSnapshot = pkgs.writeShellScriptBin "edge-snapshot" ''
          set -eu
          export PATH=${
            lib.makeBinPath [
              pkgs.git
              pkgs.coreutils
            ]
          }
          cd ${config.programs.nh.flake}
          idx=$(mktemp); trap 'rm -f "$idx"' EXIT
          cp "$(git rev-parse --git-path index)" "$idx"
          export GIT_INDEX_FILE=$idx
          git add -u
          tree=$(git write-tree)
          parent=$(git rev-parse -q --verify refs/heads/edge || git rev-parse HEAD)
          if [ "$(git rev-parse "$parent^{tree}")" = "$tree" ]; then
            echo "edge unchanged at $(git rev-parse --short "$parent")"
          else
            git update-ref refs/heads/edge "$(git commit-tree "$tree" -p "$parent" -m "edge snapshot $(date -Is)")"
            echo "edge -> $(git rev-parse --short refs/heads/edge)"
          fi
        '';
        # Reader for the rebuild-agent phase file written by
        # nixos-rebuild-agent-start (see modules/nixos/passless.nix).
        # Surfaces the approximate rebuild progress for scripts, bars, agents.
        phaseStatus = pkgs.writeShellScriptBin "nixos-rebuild-phase" ''
          # nixos-rebuild-phase — show nixos-rebuild-agent progress state.
          # Usage: nixos-rebuild-phase [--raw]
          #   default: "build 42% (hello-2.12 (3/12); running 4m13s)"
          #   --raw:   the machine-readable key=value state line
          # Exit: 0 = a rebuild state exists, 1 = idle (no rebuild this boot).
          set -euo pipefail
          f=''${REBUILD_PHASE_DIR:-/run/nixos-rebuild-agent}/phase
          if [ ! -f "$f" ]; then
            if [ "''${1:-}" = --raw ]; then
              echo "phase=idle"
            else
              echo "idle (no rebuild since last boot)"
            fi
            exit 1
          fi
          line=$(< "$f")
          [ -n "$line" ] || { echo "idle (empty state)"; exit 1; }
          if [ "''${1:-}" = --raw ]; then
            echo "$line"
            exit 0
          fi
          # detail is always the last field; everything before it splits cleanly.
          detail=''${line#*detail=}
          head_part=''${line%% detail=*}
          phase= pct= started=
          for kv in $head_part; do
            case $kv in
              phase=*) phase=''${kv#phase=} ;;
              pct=*) pct=''${kv#pct=} ;;
              started=*) started=''${kv#started=} ;;
            esac
          done
          if [ "$phase" = done ] || [ "$phase" = failed ]; then
            echo "$phase $pct% ($detail)"
            exit 0
          fi
          case $started in ""|*[!0-9]*)
            echo "$phase $pct% ($detail)"
            exit 0
            ;;
          esac
          now=$(${pkgs.coreutils}/bin/date +%s)
          s=$((now - started))
          if [ "$s" -ge 3600 ]; then
            age=$(printf '%dh%02dm' $((s / 3600)) $(((s % 3600) / 60)))
          else
            age=$(printf '%dm%02ds' $((s / 60)) $((s % 60)))
          fi
          echo "$phase $pct% ($detail; running $age)"
        '';
      in
      {
        # On-demand NixOS rebuild without interactive FIDO/pinpam.
        # Usage:  sudo systemctl start nixos-rebuild-agent
        #         journalctl -u nixos-rebuild-agent -f
        # Progress (approximate phases snapshot -> probe -> eval -> build ->
        # switch -> done/failed; see set_phase/classify_output in ExecStart):
        #         nixos-rebuild-phase                            # state file reader
        #         systemctl show -p StatusText nixos-rebuild-agent
        #         journalctl -u nixos-rebuild-agent | grep 'rebuild phase:'
        systemd.services.nixos-rebuild-agent = {
          description = "NixOS System Rebuild (on-demand, agent-triggered)";
          documentation = [ "https://github.com/nix-community/nh" ];
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          # The unit runs the switch itself: without this, switch-to-configuration
          # SIGTERMs it mid-switch (spurious failure, no post-success steps, ollama left stopped).
          restartIfChanged = false;
          stopIfChanged = false;
          # nh shells out to nix/git — must be on the unit PATH (fails with util.rs:210 otherwise).
          # openssh + cloudflared are needed for the builder health probe below
          # (root ssh honours the nix-builder Host block from programs.ssh.extraConfig).
          path = with pkgs; [
            nix
            git
            openssh
            cloudflared
          ];
          serviceConfig = {
            Type = "oneshot";
            # Use nixos-rebuild directly (nh 4.x refuses to run as root).
            # Flake path from config.programs.nh.flake (still the source of truth).
            # Branches: edge = auto-snapshot of the working tree (every rebuild),
            # dev = hand-curated checkpoints, main = last rev that built AND switched
            # (moved by this unit on success, so main is always a known-good deploy).
            # `git config rebuild.ref edge` deploys that branch's committed tip
            # (immune to other lanes' dirty work); unset = dirty working tree.
            # Best-effort builder: probe the optional remote builder and only
            # pass --build-host when it answers. Missing key, dead tunnel or
            # rotated URL all degrade to a plain local build, never a failure.
            ExecStart =
              let
                flake = config.programs.nh.flake;
                rebuild = "${lib.getExe pkgs.nixos-rebuild} switch";
              in
              pkgs.writeShellScript "nixos-rebuild-agent-start" ''
                set -u
                set -o pipefail

                # --- Rebuild phase tracking (approximate progress) ---------------
                # Phases: snapshot -> probe -> eval -> build -> switch -> done/failed.
                # classify_output streams nixos-rebuild output to the journal
                # untouched while watching for phase markers, so the file never
                # diverges from what the journal shows. pct is a rough weight
                # (eval/build dominate differently per run; nothing here is exact).
                # Surfaces:
                #   /run/nixos-rebuild-agent/phase  key=value line (pollers read it)
                #   systemctl show -p StatusText nixos-rebuild-agent
                #   journalctl -u nixos-rebuild-agent | grep 'rebuild phase:'
                # REBUILD_PHASE_DIR is overridable so the logic stays unit-testable.
                REBUILD_START=$(${pkgs.coreutils}/bin/date +%s)
                PHASE_DIR=''${REBUILD_PHASE_DIR:-/run/nixos-rebuild-agent}
                PHASE_FILE=$PHASE_DIR/phase
                ${pkgs.coreutils}/bin/mkdir -p "$PHASE_DIR"
                set_phase() { # name pct detail
                  local now detail
                  now=$(${pkgs.coreutils}/bin/date +%s)
                  detail=''${3:--}
                  printf 'phase=%s pct=%s started=%s at=%s detail=%s\n' \
                    "$1" "$2" "$REBUILD_START" "$now" "$detail" > "$PHASE_FILE.tmp"
                  ${pkgs.coreutils}/bin/mv -f "$PHASE_FILE.tmp" "$PHASE_FILE"
                  ${pkgs.systemd}/bin/systemd-notify \
                    --status="rebuild: $1 ($2%)''${detail:+ | }$detail" 2>/dev/null || true
                  echo "rebuild phase: $1 ($2%)''${detail:+ | }$detail" >&2
                }
                fmt_elapsed() {
                  local s=$(( $(${pkgs.coreutils}/bin/date +%s) - REBUILD_START ))
                  if [ "$s" -ge 3600 ]; then
                    printf '%dh%02dm' $((s / 3600)) $(((s % 3600) / 60))
                  else
                    printf '%dm%02ds' $((s / 60)) $((s % 60))
                  fi
                }
                # stdin: merged nixos-rebuild output; every line is forwarded
                # verbatim to fd2 (journal). Markers matched on this box:
                #   nix 2.34:   "these N derivations will be built:",
                #               "building '/nix/store/...drv'...", "copying path '...'"
                #   stc (rust): "switching to system configuration ...",
                #               "activating the configuration...", "stopping/
                #               restarting/starting the following units: ...",
                #               "finished switching to system configuration ..."
                #   ng:         "Done. The new configuration is <path>"
                classify_output() {
                  local cur=eval total=0 built=0 name rest pct
                  while IFS= read -r line || [ -n "$line" ]; do
                    printf '%s\n' "$line" >&2
                    case "$line" in
                      *"finished switching to system configuration"*)
                        # must precede the generic 'switching to system
                        # configuration' branch below: it is a substring of it
                        [ "$cur" = switch ] && set_phase switch 98 "switched"
                        ;;
                      *"switching to system configuration"*|*"activating the configuration"*)
                        if [ "$cur" != switch ] && [ "$cur" != done ]; then
                          cur=switch
                          set_phase switch 90 "activation"
                        fi
                        ;;
                      *"stopping the following units"*)
                        [ "$cur" = switch ] && set_phase switch 92 "stopping units"
                        ;;
                      *"restarting the following"*)
                        [ "$cur" = switch ] && set_phase switch 94 "restarting units"
                        ;;
                      *"starting the following units"*)
                        [ "$cur" = switch ] && set_phase switch 96 "starting units"
                        ;;
                      *"Done. The new configuration is"*)
                        if [ "$cur" != done ]; then
                          cur=done
                          set_phase done 100 "switched"
                        fi
                        ;;
                    esac
                    # Build markers are ignored once activation has started.
                    if [ "$cur" != switch ] && [ "$cur" != done ]; then
                      case "$line" in
                        *"will be built"*)
                          case "$line" in
                            *"these "*) rest=''${line#*these }; total=''${rest%% *} ;;
                            *) total=1 ;;
                          esac
                          case $total in ""|*[!0-9]*) total=0 ;; esac
                          built=0
                          cur=build
                          set_phase build 25 "$total drv queued"
                          ;;
                        *"will be fetched"*|*"will be copied"*|*"copying path"*)
                          if [ "$cur" = eval ]; then
                            cur=build
                            set_phase build 30 "transferring"
                          fi
                          ;;
                        *"building"*/nix/store/*.drv*)
                          rest=''${line#*/nix/store/}
                          rest=''${rest%%.drv*}
                          name=''${rest#*-}
                          built=$((built + 1))
                          if [ "$total" -gt 0 ]; then
                            pct=$((25 + (60 * built) / total))
                            [ "$pct" -gt 85 ] && pct=85
                          else
                            pct=45
                          fi
                          cur=build
                          set_phase build "$pct" "$name ($built/$total)"
                          ;;
                      esac
                    fi
                  done
                }

                build_args=()
                flake_ref=${flake}
                rev=
                set_phase snapshot 4 "agent started"
                if ref=$(git -C ${flake} config --get rebuild.ref); then
                  if [ "$ref" = edge ]; then
                    ${pkgs.util-linux}/bin/runuser -u inti -- ${edgeSnapshot}/bin/edge-snapshot >&2 || exit 1
                  fi
                  rev=$(git -C ${flake} rev-parse --verify -q "$ref") || { echo "rebuild.ref '$ref' does not exist" >&2; exit 1; }
                  echo "deploying committed tip of '$ref' (''${rev:0:8})" >&2
                  # rev pinned so a concurrent snapshot cannot change what gets deployed
                  flake_ref="git+file://${flake}?ref=$ref&rev=$rev"
                else
                  echo "rebuild.ref unset: deploying dirty working tree" >&2
                fi
                # Eval peaks at 5-9 GB; ollama's resident model (~2.4 GB) pushes the
                # 15 GB box into swap and stretches eval from minutes to ~25 min.
                if ${pkgs.systemd}/bin/systemctl is-active --quiet ollama.service; then
                  ${pkgs.systemd}/bin/systemctl stop ollama.service
                  trap '${pkgs.systemd}/bin/systemctl start ollama.service' EXIT
                fi
                set_phase probe 8 "probing remote builder"
                if probe_out=$(ssh -o BatchMode=yes -o ConnectTimeout=15 nix-builder-native true 2>&1); then
                  echo "builder nix-builder-native (c2r19s1 host) reachable: offloading with --build-host" >&2
                  build_args+=(--build-host egkuznet@nix-builder-native)
                else
                  echo "builder unreachable (tailscale + cloudflare): building locally" >&2
                  echo "probe detail: $probe_out" >&2
                fi
                # -s (--substitute-on-destination): the builder pulls
                # substitutable paths from ITS caches over its own link
                # instead of receiving them over our DERP-relayed tailnet.
                # Graceful degradation: falls back to upload when the
                # destination cannot substitute. Biggest available transfer
                # win for --build-host (single-stream `nix copy`, no
                # parallel-copy knob exists in Nix 2.34).
                set_phase eval 15 "nix eval + build started"
                # shellcheck disable=SC2086
                { ${rebuild} --flake "$flake_ref#${config.networking.hostName}" -s ''${build_args[@]} ; } 2>&1 | classify_output
                rc=$?
                if [ $rc -eq 0 ]; then
                  echo "rebuild done (exit 0), disconnecting from nix-builder" >&2
                  if [ -n "$rev" ]; then
                    ${pkgs.util-linux}/bin/runuser -u inti -- git -C ${flake} update-ref refs/heads/main "$rev" \
                      && echo "main -> ''${rev:0:8}" >&2
                  fi
                  set_phase done 100 "ok (total $(fmt_elapsed))"
                else
                  # Keep the pct the run died at. NOTE: `$(< file 2>/dev/null)`
                  # loses bash's special read-file form (empty output); check
                  # -f first and use the plain form.
                  old_pct=50
                  if [ -f "$PHASE_FILE" ]; then
                    cur=$(< "$PHASE_FILE")
                    old_pct=''${cur##*pct=}
                    old_pct=''${old_pct%% *}
                    case $old_pct in ""|*[!0-9]*) old_pct=50 ;; esac
                  fi
                  echo "rebuild FAILED (exit $rc)" >&2
                  set_phase failed "$old_pct" "exit $rc (total $(fmt_elapsed))"
                fi
                exit $rc
              '';
            # Moderate hardening - rebuild needs nix-daemon socket, activation scripts, etc.
            # NOTE 2026-09-03 (fpe): PrivateTmp/Protect* BREAK nix sandbox
            # userns creation inside this unit (systemd 261 + cachyos 7.2.2:
            # "does not support the kernel namespaces"). Rebuild is a
            # privileged deploy action, not an untrusted workload: run it
            # unconfined so source builds work when triggered via agent.
            PrivateTmp = lib.mkForce false;
            ProtectKernelTunables = lib.mkForce false;
            ProtectControlGroups = lib.mkForce false;
            # Rebuild eval is the biggest process on the box; keep earlyoom/kernel from picking it first.
            OOMScoreAdjust = -500;
            # Logging
            StandardOutput = "journal";
            StandardError = "journal";
            SyslogIdentifier = "nixos-rebuild-agent";
            # sd_notify STATUS= updates from the ExecStart script and its
            # pipeline children feed `systemctl show -p StatusText` (cosmetic
            # only: Type=oneshot lifecycle is unchanged). 'all' is required
            # because systemd-notify runs as a grandchild of the main PID.
            NotifyAccess = "all";
            # Keep done/failed visible; if the run was interrupted
            # (stop/kill/reboot mid-switch), retire the stale phase file so
            # pollers see idle instead of a live phase. This runs on EVERY
            # deactivation, hence the grep guard.
            ExecStopPost = pkgs.writeShellScript "nixos-rebuild-agent-stop" ''
              p=''${REBUILD_PHASE_DIR:-/run/nixos-rebuild-agent}/phase
              if [ -f "$p" ] && ! ${pkgs.gnugrep}/bin/grep -Eq '^phase=(done|failed)' "$p"; then
                ${pkgs.coreutils}/bin/mv -f "$p" "$p.stale"
              fi
            '';
          };
        };

        environment.systemPackages = [
          edgeSnapshot
          phaseStatus
        ];

        # Root-run nixos-rebuild reads this repo via libgit2, which refuses
        # repos not owned by the current user (fpe). Trust the flake path in
        # /etc/gitconfig so the agent service can evaluate it as root.
        programs.git.enable = true;
        programs.git.config = [
          {
            safe = {
              directory = config.programs.nh.flake;
            };
          }
        ];

        # Scoped NOPASSWD sudo: allow inti to trigger rebuild without FIDO.
        # Only this exact systemctl invocation is permitted - all other sudo
        # commands still require wheelNeedsPassword (PIN/fingerprint).
        security.sudo.extraRules = [
          {
            users = [ "inti" ];
            commands = [
              {
                command = "/run/current-system/sw/bin/systemctl start nixos-rebuild-agent";
                options = [ "NOPASSWD" ];
              }
            ];
          }
        ];

        systemd.services.passless-agent = {
          description = "Passless FIDO2 Agent Daemon";
          documentation = [ "https://github.com/pando85/passless" ];
          after = [
            "network-online.target"
            "systemd-logind.service"
          ];
          wants = [ "network-online.target" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "simple";
            ExecStart = "${pkgs.passless}/bin/passless ${toString backendArgs}";
            Restart = "on-failure";
            RestartSec = 5;
            # Filesystem isolation
            ProtectSystem = "strict";
            ProtectHome = "read-only";
            ReadWritePaths = [
              "/var/lib/passless-agent"
              "/var/run/passless-agent"
              "/var/run/passless-browser"
            ];
            PrivateTmp = true;
            # NoNewPrivileges=false required: daemon uses setuid for
            # principal/browser process isolation
            NoNewPrivileges = false;
            # Memory locking for credential protection
            LimitMEMLOCK = "64M";
            LimitNOFILE = 1024;
            # Process hardening
            ProtectKernelTunables = true;
            ProtectControlGroups = true;
            ProtectKernelModules = true;
            RestrictSUIDSGID = true;
            # Logging
            Environment = [ "PASSLESS_SYSLOG_IDENTIFIER=passless-agent" ];
            StandardOutput = "journal";
            StandardError = "journal";
            SyslogIdentifier = "passless-agent";
          };
        };

        # Create agent state and runtime directories
        systemd.tmpfiles.rules = [
          "d /var/lib/passless-agent 0700 root root -"
          "d /var/lib/passless-agent/audit 0700 root root -"
          "d /var/run/passless-agent 0755 root root -"
          "d /var/run/passless-browser 0755 root root -"
        ];

        # Persist agent state across reboots
        environment.persistence."/persist".directories = [
          "/var/lib/passless-agent"
          "/var/lib/passless-agent/audit"
        ];
      }
    ))

    # --- Human-only mode: user-level service ---
    (mkIf (!cfg.enableAgent) {
      systemd.user.services.passless = {
        description = "Passless FIDO2 Software Authenticator";
        documentation = [ "https://github.com/pando85/passless" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        wantedBy = [ "default.target" ];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.passless}/bin/passless";
          Restart = "on-failure";
          RestartSec = 5;
          NoNewPrivileges = false;
          LimitMEMLOCK = "2M";
          StandardOutput = "journal";
          StandardError = "journal";
          SyslogIdentifier = "passless";
        };
      };
    })

    # --- TPM seed sops secret (for initial provisioning) ---
    # The seed is used once during `passless tpm provision --seed-stdin`.
    # After provisioning, TPM-resident keys never leave the chip and the
    # seed file is no longer needed at runtime.
    #
    # To provision:
    #   1. Generate a seed:  head -c 32 /dev/urandom | base64 > /tmp/passless-seed.txt
    #   2. Store it:         sops secrets/passless/tpm-seed.yaml
    #   3. Provision:        passless tpm provision --seed-stdin < $(sops -d secrets/passless/tpm-seed.yaml)
    (mkIf (cfg.backend == "tpm" && cfg.tpm.portable) {
      # Example sops secret - uncomment and create the secret file:
      # sops.secrets."passless/tpm-seed" = {
      #   owner = "root";
      #   sopsFile = ../../../secrets/${config.networking.hostName}/secrets.yaml;
      # };
    })
  ]);
}
