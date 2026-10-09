# /persist backup (issue my-little-flake-4dzi).
#
# On this host /persist is the ONLY thing that survives a subvolume rollback or
# a reinstall (see AGENTS.md: `/` is a real btrfs subvolume, there is no
# restore-root wipe, and nothing snapshots @HOME per boot). That makes it the
# single point of failure for every sops secret in the repo -- `secrets/*.yaml`
# plus `home-manager/secrets/<host>/`, and the git-crypt-protected `secretdir/**`
# and `*.key`. Losing the disk destroys all of them, and nothing in the tree
# would notice.
#
# Why restic and not a tarball: a snapshot on the same disk protects against
# nothing that matters here. The failure this exists for is losing the disk, so
# the repository has to be somewhere else, and it has to be encrypted with a key
# that is not on the disk. restic gives both. The credentials do NOT
# exist yet: `secrets/common.yaml` has no `restic` key (verified
# 2026-10-09) and the `repository` default is a placeholder, so this
# module stays inert until the owner provisions a real repository and
# adds the keys via `sops secrets/common.yaml`. Enabling it sooner
# breaks the sops manifest build (`restic/encryption` below would
# reference a key that does not exist -- a stray uncommitted enable
# failed the 2026-10-09 rebuild exactly this way).
#
# Retention: `forget --keep-* --prune` keeps a bounded window and prunes in the
# same run, so the repository cannot grow without bound. Pruning inside the
# backup command means retention is a fact rather than a claim -- a forget that
# does not prune leaves the data on the backend.
#
# Loud failure: no `|| true`, no `SuccessExitStatus`, no error swallowing.
# restic exits non-zero on a failed backup and the unit goes failed. A silent
# backup failure is strictly worse than no backup, because it converts an
# unprotected secret store into one that looks protected.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.persist-backup;
  repo = "b2:${cfg.repository}";
  backupArgs = lib.concatStringsSep " " (map (p: "--tag=persist ${p}") cfg.paths);
in
{
  options.modules.persist-backup = {
    enable = lib.mkEnableOption "restic backup of /persist to an off-host repository";

    repository = lib.mkOption {
      type = lib.types.str;
      default = "persist-backup:my-little-flake";
      description = "restic repository. Off-host by construction -- a same-disk path would not survive the failure this guards against.";
    };

    # /persist is the survival set. Everything else is reproducible from the
    # flake, so backing it up would buy nothing and cost retention space.
    paths = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [ "/persist" ];
      description = "Paths to back up.";
    };

    schedule = lib.mkOption {
      type = lib.types.str;
      default = "daily";
      description = "systemd OnCalendar expression for the backup timer.";
    };

    keepDaily = lib.mkOption {
      type = lib.types.int;
      default = 7;
    };
    keepWeekly = lib.mkOption {
      type = lib.types.int;
      default = 4;
    };
    keepMonthly = lib.mkOption {
      type = lib.types.int;
      default = 12;
    };

    check = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Verify the repository is reachable before backing up.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.persist-backup = {
      description = "restic backup of /persist (issue my-little-flake-4dzi)";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      # Before an upgrade, so a machine that cannot reach the repository is
      # noticed while there is still time to fix it.
      before = [ "nixos-upgrade.service" ];

      path = [
        pkgs.restic
        pkgs.coreutils
        pkgs.gnugrep
      ];

      environment = {
        RESTIC_REPOSITORY = repo;
        # Read from a file, so the password never appears in Environment=, in
        # `systemctl show`, or in the journal. restic refuses to run with an
        # empty password, which is the correct failure mode: a missing secret
        # must stop the backup, not silently target something unintended.
        RESTIC_PASSWORD_FILE = config.sops.secrets."restic/encryption".path;
        RESTIC_CACHE_DIR = "%C/persist-backup-cache";
      };

      script = ''
        set -euo pipefail

        ${lib.optionalString cfg.check ''
          echo "persist-backup: verifying repository reachability" >&2
          restic check --no-lock
        ''}

        echo "persist-backup: backing up ${toString cfg.paths}" >&2
        restic backup ${backupArgs}

        echo "persist-backup: applying retention" >&2
        restic forget \
          --keep-daily ${toString cfg.keepDaily} \
          --keep-weekly ${toString cfg.keepWeekly} \
          --keep-monthly ${toString cfg.keepMonthly} \
          --prune

        # Prove the backup is usable rather than merely completed: a snapshot
        # covering /persist must exist and be listable. This is the cheapest
        # check that separates "the command ran" from "there is something to
        # restore".
        echo "persist-backup: verifying a snapshot exists" >&2
        restic snapshots --tag persist --json | grep -q '"short_id"' \
          || { echo "persist-backup: no /persist snapshot present after backup" >&2; exit 1; }

        echo "persist-backup: complete" >&2
      '';

      serviceConfig = {
        Type = "oneshot";
        # Root: /persist holds root-owned state and %C needs a writable cache.
        User = "root";
        # No SuccessExitStatus widening and no `-` prefix on the script: a
        # failed backup must leave this unit failed.
        TimeoutStartSec = "4h";
      };
    };

    systemd.timers.persist-backup = {
      description = "Daily restic backup of /persist";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.schedule;
        # Catch up after the machine has been off rather than skipping a day.
        # This belongs INSIDE timerConfig: `persistent` is not a timer option
        # in this NixOS version, only a timerConfig key, and setting it on the
        # timer makes the whole config fail to evaluate.
        Persistent = true;
        # Spread the start so a fleet does not hit the backend in one second.
        RandomizedDelaySec = "30m";
        AccuracySec = "1m";
      };
    };

    # `restic/encryption` from secrets/common.yaml, the slash form being the
    # sops-nix convention for a nested key (matches the `searx/exa_api_key`
    # example in hosts/stellar/sops.nix). Mode 0400 root: the unit reads it,
    # and nothing else should be able to.
    sops.secrets."restic/encryption" = {
      sopsFile = ../../secrets/common.yaml;
      mode = "0400";
      owner = "root";
      path = "/run/secrets/restic-encryption";
      restartUnits = [ "persist-backup.service" ];
    };
  };
}
