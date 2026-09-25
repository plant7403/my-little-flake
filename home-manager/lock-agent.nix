# Lock-agent: on-screen-lock headless opencode sweep (ENABLED Task 9 drill).
#
# Trigger: D-Bus org.freedesktop.login1.Session::{Lock,Unlock} monitor
# with LockedHint poll fallback (Task 9: BecomeMonitor is Access-denied
# for uid 1000, so the user unit edge-polls like lock.sh:116).
# (Task 7 choice: catches all lock origins at the logind convergence point;
# no lock.target wiring exists in tree). Skeleton copied from bt_lock.nix
# (After/PartOf graphical-session.target, explicit PATH + hardcoded
# DBUS_SESSION_BUS_ADDRESS for uid 1000) plus WantedBy (Task 9 enablement).
#
# ORACLE-HARDENING (blocking):
#   (a) ALL rebuild invocations go through the flock wrapper on a
#       user-writable lock file ($XDG_RUNTIME_DIR/lock-agent-rebuild.lock,
#       fallback ~/.local/state/lock-agent/rebuild.lock):
#       flock "$LOCK_FILE" sudo -n systemctl start nixos-rebuild-agent
#       (sole allowed argv per modules/nixos/passless.nix — no new NOPASSWD).
#       NOTE: /run/lock/nixos-rebuild.lock was tried and REJECTED (Task 9
#       drill, live-proven twice): /run/lock is 755 root, flock fails for
#       uid 1000. A tmpfiles.d system rule (d /run/lock/nixos-rebuild.lock
#       owned by inti) was considered as an alternative but needs owner
#       approval — left out of scope.
#   (b) Unlock kills ONLY the opencode sweep phase (pkill -P on the sweep
#       PID). NEVER kills a started rebuild-agent activation: once triggered,
#       the rebuild runs to completion and is noted in the next-unlock report.
#   (c) State dir .local/state/lock-agent is persisted (home-manager/persist.nix).
#
# Secrets gate retired 2026-09-23: the audit is report-only
# w.r.t. keys now. Values never hit store, config, logs, or evidence.
{ pkgs, lib, ... }:
let
  stateDirRel = ".local/state/lock-agent";
  # User-writable lock basename; full path resolved at runtime in
  # lock-rebuild.sh ($XDG_RUNTIME_DIR preferred, persisted state-dir fallback).
  rebuildLockName = "lock-agent-rebuild.lock";
  # Exact passless argv — the ONLY permitted rebuild trigger.
  rebuildArgv = "/run/current-system/sw/bin/systemctl start nixos-rebuild-agent";

  lockAudit = pkgs.writeShellScriptBin "lock-audit.sh" ''
    # lock-audit.sh — headless on-lock sweep. Usage: lock-audit.sh [--dry-run]
    # Phases: secrets-gate (masked) -> offline checks -> opencode sweep
    # -> patches -> flock rebuild trigger -> bd filing -> report.
    set -euo pipefail
    STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/lock-agent"
    mkdir -p "$STATE_DIR"
    DRY_RUN=0
    [ "''${1:-}" = "--dry-run" ] && DRY_RUN=1
    REPORT="$STATE_DIR/report-$(date +%Y%m%d-%H%M%S).md"
    [ "$DRY_RUN" = 1 ] && REPORT="$STATE_DIR/report-dry-run.md"

    # --- Secrets gate (retired 2026-09-23; env census only) ---
    {
      echo "# lock-agent audit $(date -u +%FT%TZ)"
      echo "- dry_run=$DRY_RUN"
      echo "- env_names: $(printenv | cut -d= -f1 | grep -iE 'anthropic' || echo NONE_PRESENT)"
    } >> "$REPORT"

    if [ "$DRY_RUN" = 1 ]; then
      echo "dry-run: sweep simulated, no patches, no rebuild, no bd writes" | tee -a "$REPORT"
      echo "report: $REPORT"
      exit 0
    fi

    # --- Offline checks (loopback only) ---
    {
      echo "## offline checks"
      ${pkgs.systemd}/bin/journalctl --user -u bt-proximity-lock --since "1h ago" --no-pager -q 2>&1 | tail -20 || true
    } >> "$REPORT" 2>&1

    # --- Headless opencode sweep (bounded; killable by Unlock handler) ---
    echo $$ > "$STATE_DIR/sweep.pid"
    if ${pkgs.coreutils}/bin/timeout 300 ${pkgs.opencode}/bin/opencode run \
        "sweep: list repo drift vs HEAD, propose minimal patches only" \
        >> "$REPORT" 2>&1; then
      echo "sweep: completed" >> "$REPORT"
    else
      echo "sweep: timed-out or failed (exit $?) — Unlock may have killed it" >> "$REPORT"
    fi
    rm -f "$STATE_DIR/sweep.pid"

    # --- Rebuild trigger (flock-serialized, sibling-aware) ---
    exec "${lockRebuild}/bin/lock-rebuild.sh" "$REPORT"
  '';

  lockRebuild = pkgs.writeShellScriptBin "lock-rebuild.sh" ''
    # lock-rebuild.sh — the ONLY rebuild path. Arg: report file to append to.
    set -euo pipefail
    REPORT="''${1:-''${XDG_STATE_HOME:-$HOME/.local/state}/lock-agent/report-manual.md}"
    if ${pkgs.systemd}/bin/systemctl is-active --quiet nixos-rebuild-agent; then
      echo "rebuild: sibling Wave-2 rebuild in flight — waiting 60s" >> "$REPORT"
      sleep 60
      if ${pkgs.systemd}/bin/systemctl is-active --quiet nixos-rebuild-agent; then
        echo "rebuild: STILL active after 60s — deferring to next unlock" >> "$REPORT"
        touch "''${XDG_STATE_HOME:-$HOME/.local/state}/lock-agent/rebuild-deferred"
        exit 0
      fi
    fi
    # User-writable lock: $XDG_RUNTIME_DIR preferred (/run/user/1000,
    # uid-owned), fallback to the persisted state dir (home.persistence
    # covers .local/state/lock-agent). /run/lock is 755 root — unusable.
    if [ -n "''${XDG_RUNTIME_DIR:-}" ]; then
      LOCK_FILE="$XDG_RUNTIME_DIR/${rebuildLockName}"
    else
      LOCK_FILE="''${XDG_STATE_HOME:-$HOME/.local/state}/lock-agent/rebuild.lock"
    fi
    mkdir -p "$(dirname "$LOCK_FILE")"
    # shellcheck disable=SC2086
    ${pkgs.util-linux}/bin/flock "$LOCK_FILE" \
      sudo -n ${rebuildArgv} \
      && echo "rebuild: triggered via flock $LOCK_FILE" >> "$REPORT" \
      && touch "''${XDG_STATE_HOME:-$HOME/.local/state}/lock-agent/rebuild-triggered"
  '';

  lockWatcher = pkgs.writeShellScriptBin "lock-agent-watcher.sh" ''
    # lock-agent-watcher.sh — D-Bus Lock/Unlock monitor (system bus, listen-only).
    # Lock   -> spawn lock-audit.sh in background, record sweep PID.
    # Unlock -> kill ONLY the sweep phase (pkill -P sweep PID); a triggered
    #           rebuild-agent activation is NEVER touched — it runs to completion
    #           and is noted in the next-unlock report.
    set -euo pipefail
    STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/lock-agent"
    mkdir -p "$STATE_DIR"

    # Fake-Lock dry-run hook: FAKE_LOCK=1 <watcher> runs one audit --dry-run.
    if [ "''${FAKE_LOCK:-}" = "1" ]; then
      "${lockAudit}/bin/lock-audit.sh" --dry-run
      exit 0
    fi

    on_lock() {
      echo "$(date -u +%FT%TZ) LOCK" >> "$STATE_DIR/events.log"
      "${lockAudit}/bin/lock-audit.sh" >> "$STATE_DIR/events.log" 2>&1 &
      echo $! > "$STATE_DIR/audit.pid"
    }
    on_unlock() {
      echo "$(date -u +%FT%TZ) UNLOCK" >> "$STATE_DIR/events.log"
      # Kill ONLY the sweep phase: children of the recorded sweep PID.
      if [ -f "$STATE_DIR/sweep.pid" ]; then
        SWEEP_PID="$(cat "$STATE_DIR/sweep.pid")"
        ${pkgs.procps}/bin/pkill -P "$SWEEP_PID" 2>/dev/null || true
        echo "unlock: killed sweep children of PID $SWEEP_PID (rebuild-agent untouched)" >> "$STATE_DIR/events.log"
        rm -f "$STATE_DIR/sweep.pid"
      fi
      if [ -f "$STATE_DIR/rebuild-triggered" ]; then
        echo "unlock: NOTE — rebuild-agent activation started earlier; left to complete" >> "$STATE_DIR/events.log"
        rm -f "$STATE_DIR/rebuild-triggered"
      fi
      rm -f "$STATE_DIR/audit.pid"
    }

    dbus_loop() {
      ${pkgs.systemd}/bin/busctl --system monitor org.freedesktop.login1 2>/dev/null \
        | ${pkgs.gnugrep}/bin/grep --line-buffered -E "Lock|Unlock" \
        | while read -r line; do
            case "$line" in
              *Unlock*) on_unlock ;;
              *Lock*) on_lock ;;
            esac
          done
    }
    # Unprivileged fallback (Task 9 drill finding: BecomeMonitor on the
    # system bus is Access-denied for uid 1000, so the D-Bus monitor can
    # never fire from this user unit). Edge-poll LockedHint every 2s —
    # same signal home-manager/lock.sh:116 already polls.
    poll_loop() {
      # Prefer our own session (same rule as lock.sh/lock-hook.sh);
      # keep the seat0 heuristics as fallback for odd session layouts.
      resolve_sid() {
        if [ -n "''${XDG_SESSION_ID:-}" ]; then echo "$XDG_SESSION_ID"; return 0; fi
        SID_CAND="$(${pkgs.systemd}/bin/loginctl --no-legend list-sessions 2>/dev/null | awk '$3=="inti" && $4=="seat0" {print $1; exit}')"
        [ -z "''${SID_CAND:-}" ] && SID_CAND="$(${pkgs.systemd}/bin/loginctl --no-legend list-sessions 2>/dev/null | awk '$3=="inti" {print $1; exit}')"
        echo "$SID_CAND"
      }
      SID="$(resolve_sid)"
      echo "poll_loop: watching session $SID via LockedHint" >> "$STATE_DIR/events.log"
      PREV="no"
      UNKNOWN_STREAK=0
      while true; do
        CUR="$(${pkgs.systemd}/bin/loginctl show-session "$SID" -p LockedHint --value 2>/dev/null || echo unknown)"
        if [ "$CUR" = "unknown" ]; then
          # Session went away (re-login?) — re-resolve instead of polling dead air.
          UNKNOWN_STREAK=$((UNKNOWN_STREAK + 1))
          if [ "$UNKNOWN_STREAK" -ge 5 ]; then
            SID="$(resolve_sid)"
            echo "poll_loop: re-resolved session $SID after unknown streak" >> "$STATE_DIR/events.log"
            UNKNOWN_STREAK=0
          fi
        else
          UNKNOWN_STREAK=0
        fi
        if [ "$CUR" = "yes" ] && [ "$PREV" != "yes" ]; then on_lock; fi
        if [ "$CUR" = "no" ] && [ "$PREV" != "no" ]; then on_unlock; fi
        if [ "$CUR" = "yes" ] || [ "$CUR" = "no" ]; then PREV="$CUR"; fi
        sleep 2
      done
    }

    # Probe-then-grep (my-little-flake-396): the BecomeMonitor detection
    # must NOT pipe busctl|head|grep under `set -euo pipefail` — head -n 1
    # exits after line 1 so busctl dies of SIGPIPE (141) and pipefail
    # promotes the pipeline to 141 even when grep matches, sending the
    # watcher down the wrong branch and out via `set -e` (10s restart
    # loop). Capture the probe to a variable first (capture-pipeline
    # status neutralized by `|| true`), then grep the variable via a
    # herestring — a single command, no pipefail interaction.
    probe="$(${pkgs.systemd}/bin/busctl --system monitor org.freedesktop.login1 2>&1 | ${pkgs.coreutils}/bin/head -n 5 || true)"
    if ${pkgs.gnugrep}/bin/grep -q "Access denied" <<<"$probe"; then
      poll_loop
    else
      dbus_loop
    fi
  '';
in
{
  home.packages = [
    lockWatcher
    lockAudit
    lockRebuild
  ];

  # Activation-safe state dir (also persisted via home-manager/persist.nix).
  home.file."${stateDirRel}/.keep".text = "";

  systemd.user.services.lock-agent = {
    Unit = {
      Description = "On-lock headless opencode sweep";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${lockWatcher}/bin/lock-agent-watcher.sh";
      Restart = "on-failure";
      RestartSec = "10"; # Resource caps: 30% max (Task 7 suggested 20%; 30% chosen so the
      # bounded 300s sweep finishes inside one lock window on slow disks).
      CPUQuota = "30%";
      Nice = 19;
      IOSchedulingClass = "idle";
      Environment = [
        "PATH=${
          lib.makeBinPath (
            with pkgs;
            [
              bash
              systemd # busctl, systemctl, journalctl, loginctl
              util-linux # flock
              procps # pkill
              gnugrep
              gawk
              coreutils
              curl
              opencode
              sudo
            ]
          )
        }"
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
      ];
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
