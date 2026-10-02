#!/usr/bin/env bash
# =============================================================================
# failure-notify.sh — systemd OnFailure handler for failed units
#
# Called by failure-notification@%n.service with %i = failed unit name.
# Actions:
#   1. Always: notify-send with unit name
#   2. Always: file a beads issue (unless one already exists for this unit)
#   3. If screen is locked: trigger opencode-background.service for autofix
#
# Flap protection:
#   - Skip filing if an open beads issue already exists for the same unit
#   - Rate-limit: no more than 1 issue per unit per 30 minutes
#   - Rate-limit popups: no more than 1 notification per unit per 10 minutes
#     (a crash-looping unit must not produce a popup storm)
#
# Transient-failure suppression (added 2026-10-02): the toplevel drop-in wires
# OnFailure= on EVERY unit, so units that fail during a deliberate shutdown, a
# no-op switch, or a WARP identity rotation each minted a P3 issue. Those are
# not defects. IGNORE_UNITS (space-separated, overridable via the unit's
# environment) suppresses issue filing AND popups for them.
# =============================================================================

set -euo pipefail

UNIT="${1:?Usage: failure-notify.sh <unit-name>}"
RATE_LIMIT_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/failure-notify"
RATE_LIMIT_FILE="${RATE_LIMIT_DIR}/${UNIT//\//-}.rate"
RATE_LIMIT_SECONDS=1800  # 30 minutes
NOTIFY_RATE_LIMIT_FILE="${RATE_LIMIT_DIR}/${UNIT//\//-}.notify-rate"
NOTIFY_RATE_LIMIT_SECONDS=600 # 10 minutes

# Units whose failure is expected under normal operation. Every entry here needs
# a journal line proving the failure is transient — a suppression list without
# evidence is how real defects go dark, so keep it short.
#
#   nixos-rebuild-switch-to-configuration  k29d: the switch itself logged
#       "Deactivated successfully"; the failure belonged to another unit, so
#       this is a knock-on report, not a broken switch.
#   cloudflare-warp  djlv: deliberate teardown ("Stopping WarpConnection" ->
#       Deactivated), i.e. warp-cli shutdown, not a crash.
#   warp-svc  newly supervised with Restart=always, so every crash reports
#       through OnFailure before systemd brings it straight back.
#   systemd-journal-upload  grafana-logs.nix:26-28 already documents this
#       exiting 4 at switch time and tripping the toplevel OnFailure.
#
# NOT here on purpose: scx.service and victoriametrics.service. Neither was
# shown to flap, and silencing a real scheduler or metrics-store failure would
# trade visibility for a quieter --failed.
IGNORE_UNITS="${IGNORE_UNITS:-\
nixos-rebuild-switch-to-configuration.service \
cloudflare-warp.service \
warp-svc.service \
systemd-journal-upload.service}"

is_ignored() {
  local candidate
  for candidate in $IGNORE_UNITS; do
    if [[ "$candidate" == "$UNIT" ]]; then
      return 0
    fi
  done
  return 1
}

SYSTEM_USER="${SYSTEM_USER:-inti}"
LOG_TAG="failure-notify"

# bd discovers its workspace from the cwd; this service runs with cwd=/,
# so point it at the repo explicitly (else every trigger logs
# 'no beads database found' / 'Failed to file beads issue' and flap
# protection never matches). Keeps working if the service ever gains a
# WorkingDirectory (env wins, harmless duplication).
BEADS_DIR="${BEADS_DIR:-/home/inti/my-little-flake/.beads}"
export BEADS_DIR

log() {
  logger -t "$LOG_TAG" "$*"
}

notify() {
  notify-send -a "systemd-failure" -i dialog-error "$1" "$2" 2>/dev/null || true
}

# --- Setup rate-limit directory ------------------------------------------------
mkdir -p "$RATE_LIMIT_DIR"

# --- Flap protection: check if issue already exists for this unit -------------
check_existing_issue() {
  # `bd search` is full-text and reads the backslash in systemd's escaped unit
  # names (\x2d for '-', \x2f for '/') as a query escape, so searching the literal
  # unit name never matches. Verified: the full name returns 0 hits while the
  # backslash-free prefix returns every match. That silently defeated flap
  # protection and filed a duplicate issue on every activation.
  local result safe
  safe="${UNIT%%\\*}"
  result=$(bd search "service failure: ${safe}" --status open --json 2>/dev/null) || true
  if echo "$result" | jq -e 'length > 0' >/dev/null 2>&1; then
    log "Open beads issue already exists for ${UNIT} — skipping creation"
    return 0
  fi
  return 1
}

# --- Rate-limit check (beads issues) --------------------------------------------
check_rate_limit() {
  if [[ -f "$RATE_LIMIT_FILE" ]]; then
    local last_time
    last_time=$(cat "$RATE_LIMIT_FILE" 2>/dev/null || echo "0")
    local now
    now=$(date +%s)
    local elapsed=$(( now - last_time ))
    if [[ $elapsed -lt $RATE_LIMIT_SECONDS ]]; then
      log "Rate-limited for ${UNIT} (${elapsed}s < ${RATE_LIMIT_SECONDS}s) — skipping"
      return 0
    fi
  fi
  return 1
}

# --- Rate-limit check (desktop popups) ----------------------------------------
check_notify_rate_limit() {
  if [[ -f "$NOTIFY_RATE_LIMIT_FILE" ]]; then
    local last_time
    last_time=$(cat "$NOTIFY_RATE_LIMIT_FILE" 2>/dev/null || echo "0")
    local now
    now=$(date +%s)
    local elapsed=$(( now - last_time ))
    if [[ $elapsed -lt $NOTIFY_RATE_LIMIT_SECONDS ]]; then
      log "Notify rate-limited for ${UNIT} (${elapsed}s < ${NOTIFY_RATE_LIMIT_SECONDS}s) — skipping popup"
      return 0
    fi
  fi
  return 1
}

# --- Get journal excerpt ------------------------------------------------------
get_journal_excerpt() {
  # Failed units are system-level — use system journal (inti has systemd-journal group)
  local excerpt
  excerpt=$(journalctl -u "$UNIT" -n 50 --no-pager 2>/dev/null) || \
    excerpt="(journal not available for ${UNIT})"
  echo "$excerpt"
}

# --- Check if screen is locked (reuses lock.sh pattern) -----------------------
# Resolve the *graphical* session (class=user, the one owning the seat/TTY).
# Matching the first line that merely contains the username selects the systemd
# --user *manager* session, which has no LockedHint of its own -- so the answer
# is meaningless and autofix either never fires or fires on an unlocked screen.
is_screen_locked() {
  loginctl show-session "$(loginctl --no-legend | awk -v u="${SYSTEM_USER}" '$3==u && $6=="user" {print $1; exit}')" \
    --property=LockedHint --value 2>/dev/null | grep -q "yes"
}

# =============================================================================
# MAIN
# =============================================================================

log "Unit ${UNIT} failed"

# --- 0. Transient-failure suppression -----------------------------------------
if is_ignored; then
  log "Unit ${UNIT} is in IGNORE_UNITS — expected/transient failure, not filing"
  exit 0
fi

# --- 1. Notify (popup rate-limited; issue filing below is unaffected) -----------
if check_notify_rate_limit; then
  : # already logged; fall through to issue filing
else
  notify "⚠️ Service failed" "Unit: ${UNIT}"
  date +%s > "$NOTIFY_RATE_LIMIT_FILE"
fi

# --- 2. Flap protection: skip if issue exists or rate-limited -----------------
if check_existing_issue; then
  exit 0
fi

if check_rate_limit; then
  exit 0
fi

# --- 3. Get journal excerpt for issue description -----------------------------
JOURNAL_EXCERPT=$(get_journal_excerpt)

# --- 4. File beads issue ------------------------------------------------------
ISSUE_TITLE="service failure: ${UNIT}"
ISSUE_DESC="Unit ${UNIT} failed at $(date -Iseconds).

Journal excerpt (last 50 lines):
\`\`\`
${JOURNAL_EXCERPT}
\`\`\`

This issue was auto-filed by failure-notify.sh.

To investigate:
\`\`\`bash
journalctl -u ${UNIT} -n 100 --no-pager
systemctl status ${UNIT}
\`\`\`"

# Create issue and capture ID for rate-limit
ISSUE_ID=$(bd create "$ISSUE_TITLE" \
  --type bug \
  --priority 3 \
  --description "$ISSUE_DESC" \
  --silent 2>/dev/null) || true

if [[ -n "$ISSUE_ID" ]]; then
  log "Filed beads issue ${ISSUE_ID} for ${UNIT}"
  # Record timestamp for rate-limit
  date +%s > "$RATE_LIMIT_FILE"
else
  log "Failed to file beads issue for ${UNIT}"
fi

# --- 5. Conditional autofix: only when screen is locked -----------------------
if is_screen_locked; then
  log "Screen locked — triggering opencode-background for autofix"
  # Write guard file for dispatcher (contains "failure:<unit-name>")
  GUARD_FILE="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/opencode-dispatcher-guard"
  echo "failure:${UNIT}" > "$GUARD_FILE"
  # Start dispatcher (reads failure: prefix from guard file, sets FAILURE_UNIT internally)
  systemctl --user start opencode-background.service 2>/dev/null || true
  log "Triggered opencode-background for ${UNIT}"
else
  log "Screen unlocked — skipping autofix"
fi
