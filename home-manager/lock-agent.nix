# Lock-agent: on-screen-lock headless opencode sweep (DISABLED until Task 9).
#
# Trigger: D-Bus org.freedesktop.login1.Session::{Lock,Unlock} monitor
# (Task 7 choice: catches all lock origins at the logind convergence point;
# no lock.target wiring exists in tree). Skeleton copied from bt_lock.nix
# (After/PartOf graphical-session.target, explicit PATH + hardcoded
# DBUS_SESSION_BUS_ADDRESS for uid 1000) MINUS WantedBy — Task 9 owns
# enablement + drill, so this unit must NOT autostart.
#
# ORACLE-HARDENING (blocking):
#   (a) ALL rebuild invocations go through the flock wrapper:
#       flock /run/lock/nixos-rebuild.lock sudo -n systemctl start nixos-rebuild-agent
#       (sole allowed argv per modules/nixos/passless.nix — no new NOPASSWD).
#   (b) Unlock kills ONLY the opencode sweep phase (pkill -P on the sweep
#       PID). NEVER kills a started rebuild-agent activation: once triggered,
#       the rebuild runs to completion and is noted in the next-unlock report.
#   (c) State dir .local/state/lock-agent is persisted (home-manager/persist.nix).
#
# Secrets gate (Task 7 proof): key_env name OPLIRE_API_KEY resolves at
# runtime via $(cat /run/secrets/oplire-api-key); dry-run proves non-empty
# with MASKED output only (${#VAR} length / test -n). Values never hit
# store, config, logs, or evidence.
{ pkgs, lib, ... }:
let
  stateDirRel = ".local/state/lock-agent";
  rebuildLock = "/run/lock/nixos-rebuild.lock";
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

    # --- Secrets gate (key_env, masked proof only) ---
    export OPLIRE_API_KEY="''${OPLIRE_API_KEY:-$(cat /run/secrets/oplire-api-key 2>/dev/null || true)}"
    if [ -n "''${OPLIRE_API_KEY:-}" ]; then
      echo "secrets-gate: OPLIRE_API_KEY resolves, length=''${#OPLIRE_API_KEY} (value MASKED)" | tee -a "$REPORT"
    else
      echo "secrets-gate: OPLIRE_API_KEY EMPTY — auto-fix disabled, report-only mode" | tee -a "$REPORT"
      DRY_RUN=1
    fi
    {
      echo "# lock-agent audit $(date -u +%FT%TZ)"
      echo "- dry_run=$DRY_RUN"
      echo "- env_names: $(printenv | cut -d= -f1 | grep -iE 'oplire|anthropic' || echo NONE_PRESENT)"
    } >> "$REPORT"

    if [ "$DRY_RUN" = 1 ]; then
      echo "dry-run: sweep simulated, no patches, no rebuild, no bd writes" | tee -a "$REPORT"
      echo "report: $REPORT"
      exit 0
    fi

    # --- Offline checks (no network except loopback oplire :8080) ---
    {
      echo "## offline checks"
      ${pkgs.systemd}/bin/journalctl --user -u bt-proximity-lock --since "1h ago" --no-pager -q 2>&1 | tail -20 || true
      ${pkgs.curl}/bin/curl -sf --max-time 5 http://127.0.0.1:8080/v1/models >/dev/null \
        && echo "oplire :8080 reachable" || echo "oplire :8080 UNREACHABLE (offline-only mode)"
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
    # shellcheck disable=SC2086
    ${pkgs.util-linux}/bin/flock ${rebuildLock} \
      sudo -n ${rebuildArgv} \
      && echo "rebuild: triggered via flock ${rebuildLock}" >> "$REPORT" \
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

    ${pkgs.systemd}/bin/busctl --system monitor org.freedesktop.login1 2>/dev/null \
      | ${pkgs.gnugrep}/bin/grep --line-buffered -E "Lock|Unlock" \
      | while read -r line; do
          case "$line" in
            *Unlock*) on_unlock ;;
            *Lock*) on_lock ;;
          esac
        done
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
      Description = "On-lock headless opencode sweep (disabled until Task 9 drill)";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${lockWatcher}/bin/lock-agent-watcher.sh";
      Restart = "on-failure";
      RestartSec = "10";
      # Resource caps: 30% max (Task 7 suggested 20%; 30% chosen so the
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
    # NOTE: NO Install.WantedBy — Task 9 owns enablement + drill.
  };
}
