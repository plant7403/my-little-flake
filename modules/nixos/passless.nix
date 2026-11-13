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
      in
      {
        # On-demand NixOS rebuild without interactive FIDO/pinpam.
        # Usage:  sudo systemctl start nixos-rebuild-agent
        #         journalctl -u nixos-rebuild-agent -f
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
                build_args=()
                flake_ref=${flake}
                rev=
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
                # shellcheck disable=SC2086
                ${rebuild} --flake "$flake_ref#${config.networking.hostName}" -s ''${build_args[@]}
                rc=$?
                if [ $rc -eq 0 ]; then
                  echo "rebuild done (exit 0), disconnecting from nix-builder" >&2
                  if [ -n "$rev" ]; then
                    ${pkgs.util-linux}/bin/runuser -u inti -- git -C ${flake} update-ref refs/heads/main "$rev" \
                      && echo "main -> ''${rev:0:8}" >&2
                  fi
                else
                  echo "rebuild FAILED (exit $rc)" >&2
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
          };
        };

        environment.systemPackages = [ edgeSnapshot ];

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
