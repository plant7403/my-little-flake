#!/bin/sh
# =============================================================================
# opencode-dispatcher.sh — background opencode run triggered on lock
#
# Called by opencode-background.service. Reads GUARD_EXIT from
# $XDG_RUNTIME_DIR/opencode-dispatcher-guard (written by lock-hook.sh).
#
# Contract:
#   - NEVER commits, pushes, or runs nixos-rebuild switch
#   - Leaves edits uncommitted for user review
#   - Sends notify-send summary on completion or abort
#   - Holds systemd-inhibit while working (prevents idle suspend)
#   - Logs to ~/.local/state/opencode-dispatcher/logs/
#   - Respects unlock signal: polls LockedHint, kills opencode on unlock
# =============================================================================

set -eu

# --- Configuration -----------------------------------------------------------
FLAKE_DIR="/home/inti/my-little-flake"
LOG_DIR="${HOME}/.local/state/opencode-dispatcher/logs"
LOCK_POLL_INTERVAL=5  # seconds between unlock checks
SYSTEM_USER="${SYSTEM_USER:-inti}"
XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
GUARD_FILE="$XDG_RUNTIME_DIR/opencode-dispatcher-guard"

# --- Setup -------------------------------------------------------------------
mkdir -p "$LOG_DIR"
TIMESTAMP=$(date '+%Y-%m-%d_%H-%M-%S')
LOG_FILE="${LOG_DIR}/dispatch_${TIMESTAMP}.log"

# Redirect all output to log file
exec > >(tee -a "$LOG_FILE") 2>&1

log() {
  echo "[$(date '+%H:%M:%S')] $*"
}

notify() {
  notify-send -a "opencode-dispatcher" -i computer "$1" "$2" 2>/dev/null || true
}

# Resolve the *graphical* session (class=user, the one owning the seat/TTY).
# Matching the first line that merely contains the username selects the systemd
# --user *manager* session, which has no LockedHint of its own, making this
# check meaningless. Kept in sync with failure-notify.sh.
is_screen_locked() {
    loginctl show-session "$(loginctl --no-legend | awk -v u="$SYSTEM_USER" '$3==u && $6=="user" {print $1; exit}')" \
        --property=LockedHint --value 2>/dev/null | grep -q "yes"
}

# --- Read guard result from lock-hook ----------------------------------------
MODE=0
FAILURE_UNIT="${FAILURE_UNIT:-}"
if [[ -f "$GUARD_FILE" ]]; then
    GUARD_CONTENT=$(cat "$GUARD_FILE")
    rm -f "$GUARD_FILE"
    # Check if guard file contains failure: prefix (from failure-notify.sh)
    if [[ "$GUARD_CONTENT" == failure:* ]]; then
        FAILURE_UNIT="${GUARD_CONTENT#failure:}"
        MODE=0
        log "Guard file indicates failure-triggered run for unit: $FAILURE_UNIT"
    else
        MODE="$GUARD_CONTENT"
    fi
else
    log "No guard file found — defaulting to full run"
    MODE=0
fi

case "$MODE" in
    0)
        log "=== FULL RUN MODE ==="
        FAILURE_CONTEXT=""
        if [[ -n "$FAILURE_UNIT" ]]; then
            FAILURE_CONTEXT="
**FAILURE-TRIGGERED RUN**: Unit '${FAILURE_UNIT}' failed.
Priority triage for this unit:
- Run: journalctl -u ${FAILURE_UNIT} -n 100 --no-pager
- Run: systemctl status ${FAILURE_UNIT}
- Determine root cause from the journal
- Apply the minimal fix (edit file, leave uncommitted)
- If the fix requires nixos-rebuild, document the command for the user
"
        fi
        RUN_PROMPT="You are a NixOS system dispatcher running in FULL mode.
You may edit files, but NEVER commit, push, or run nixos-rebuild switch.
Your workflow:
${FAILURE_CONTEXT}1. Run 'bd ready --json' to list open issues
2. Triage: investigate each issue, determine fix priority
3. For the highest-priority fixable issue:
   a. Read the relevant files
   b. Make the minimal edit
   c. Run 'nix flake check --no-build' to verify
   d. Run 'nix build .#<pkg>' if a package changed
   e. Leave edits UNCOMMITTED
4. Summarize what you did and what needs user action
Be concise. Focus on the highest-impact fix."
        ;;
    1)
        log "=== ANALYZE-ONLY MODE ==="
        RUN_PROMPT="You are a NixOS system dispatcher running in ANALYZE-ONLY mode.
Do NOT edit any files. Do NOT create or modify code.
Your job is read-only triage:
1. Run 'bd ready --json' to list open issues
2. For each issue, investigate by reading relevant files and running read-only commands
3. File new beads issues for any problems you discover
4. Summarize findings
Be concise. Focus on actionable findings."
        ;;
    *)
        log "Unknown guard exit code: $MODE — aborting"
        exit 0
        ;;
esac

# --- Acquire idle inhibitor ---------------------------------------------------
INHIBIT_PID=""
if command -v systemd-inhibit >/dev/null 2>&1; then
    systemd-inhibit --what=idle:sleep --who="opencode-dispatcher" \
        --why="Background dispatch running" --mode=delay &
    INHIBIT_PID=$!
    log "Acquired idle inhibitor (PID: $INHIBIT_PID)"
fi

# --- Cleanup on exit ----------------------------------------------------------
cleanup() {
    log "Cleaning up..."
    if [[ -n "${INHIBIT_PID:-}" ]]; then
        kill "$INHIBIT_PID" 2>/dev/null || true
    fi
    local elapsed=$(( $(date +%s) - START_TIME ))
    local minutes=$(( elapsed / 60 ))
    local seconds=$(( elapsed % 60 ))
    notify "opencode dispatch finished" \
        "Mode: ${MODE} | Duration: ${minutes}m${seconds}s | Log: $(basename "$LOG_FILE")"
    log "Dispatch completed in ${minutes}m${seconds}s"
}
trap cleanup EXIT

START_TIME=$(date +%s)
log "=== opencode-dispatcher starting (mode=$MODE) ==="
log "Flake dir: $FLAKE_DIR"
log "Log file: $LOG_FILE"

# --- Check if already running -------------------------------------------------
EXISTING=$(systemctl --user is-active opencode-background.service 2>/dev/null || echo "inactive")
if [[ "$EXISTING" == "active" ]]; then
    log "Dispatcher already running — aborting"
    exit 0
fi

# --- Verify screen is still locked before starting ----------------------------
if ! is_screen_locked; then
    log "Screen already unlocked — aborting"
    exit 0
fi

# --- Run opencode in background with unlock monitoring ------------------------
log "Starting opencode run..."
cd "$FLAKE_DIR"

# Start opencode in background
opencode run "$RUN_PROMPT" --dir "$FLAKE_DIR" --format json --model local-proxy/space-bunny-free &
OPENCODE_PID=$!
log "opencode started (PID: $OPENCODE_PID)"

# --- Monitor for unlock while opencode runs -----------------------------------
while kill -0 "$OPENCODE_PID" 2>/dev/null; do
    sleep "$LOCK_POLL_INTERVAL"
    if ! is_screen_locked; then
        log "Screen unlocked — killing opencode (PID: $OPENCODE_PID)"
        kill "$OPENCODE_PID" 2>/dev/null || true
        wait "$OPENCODE_PID" 2>/dev/null || true
        notify "opencode dispatch aborted" "Screen unlocked — run terminated early"
        exit 0
    fi
done

# opencode finished normally
wait "$OPENCODE_PID" 2>/dev/null
EXIT_CODE=$?
log "opencode exited with code $EXIT_CODE"

if [[ "$EXIT_CODE" -eq 0 ]]; then
    notify "opencode dispatch complete" "All tasks finished successfully"
else
    notify "opencode dispatch failed" "Exit code: $EXIT_CODE — check log"
fi
