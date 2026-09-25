#!/usr/bin/env bash
# =============================================================================
# lock-hook.sh — runs on every screen lock (via systemd-lock-handler)
#
# Triggered by session-lock.target (activated by systemd-lock-handler when
# logind emits Lock signal — covers noctalia, loginctl, noctalia-idle).
#
# Writes GUARD_EXIT to $XDG_RUNTIME_DIR/opencode-dispatcher-guard for the
# dispatcher to read. Then starts opencode-background.service.
#
# Exit codes (consumed by opencode-background.service):
#   0 = all guards pass → proceed with full opencode run
#   1 = analyze-only   → read-only triage + file issues, no edits
#   2 = skip           → do not start dispatcher
# =============================================================================

set -eu

LOG_TAG="lock-hook"
XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
GUARD_FILE="$XDG_RUNTIME_DIR/opencode-dispatcher-guard"

log() {
  logger -t "$LOG_TAG" "$*"
}

# --- Environment (matches bt_lock.nix explicit PATH pattern) ------------------
WLAN_INTERFACE="${WLAN_INTERFACE:-wlp0s20f3}"
TRUSTED_NETWORKS="${TRUSTED_NETWORKS:-}"
TRUSTED_ROUTER_IP="${TRUSTED_ROUTER_IP:-192.168.1.1}"
TRUSTED_ROUTER_MAC="${TRUSTED_ROUTER_MAC:-AA:BB:CC:DD:EE:FF}"
SYSTEM_USER="${SYSTEM_USER:-inti}"

# --- Helper: check if screen is still locked ---------------------------------
is_screen_locked() {
    # Same rule as lock.sh: our own session first, first match as fallback.
    local session="${XDG_SESSION_ID:-}"
    if [[ -z "$session" ]]; then
        session=$(loginctl | awk "/$SYSTEM_USER/ {print \$1; exit}")
    fi
    [[ -n "$session" ]] && loginctl show-session "$session" \
        --property=LockedHint --value 2>/dev/null | grep -q "yes"
}

# --- Helper: check power status (AC or battery >= 50%) -----------------------
check_power() {
    # Try UPower first (covers laptops with BAT0)
    local bat_info
    bat_info=$(upower -i /org/freedesktop/UPower/devices/battery_BAT0 2>/dev/null) || true

    if [[ -n "$bat_info" ]]; then
        local on_battery
        on_battery=$(echo "$bat_info" | awk '/on-battery/{print $2}')
        local percentage
        percentage=$(echo "$bat_info" | awk '/percentage/{print $2}' | tr -d '%')

        if [[ "$on_battery" == "yes" ]]; then
            if [[ -n "$percentage" && "$percentage" -ge 50 ]]; then
                log "[Power] On battery at ${percentage}% — sufficient"
                return 0
            else
                log "[Power] On battery at ${percentage:-?}% — skipping"
                return 1
            fi
        else
            log "[Power] On AC power — good"
            return 0
        fi
    fi

    # No battery detected (desktop) — always OK
    log "[Power] No battery found (desktop?) — good"
    return 0
}

# --- Helper: check network trust (reuses lock.sh logic) ----------------------
check_network_trust() {
    local current_ssid current_bssid
    current_ssid=$(iwgetid "$WLAN_INTERFACE" -r 2>/dev/null) || true
    current_bssid=$(iw dev "$WLAN_INTERFACE" link 2>/dev/null | awk '/Connected to/ {print toupper($3)}') || true

    if [[ -z "$current_ssid" || -z "$current_bssid" ]]; then
        log "[Network] No active WiFi connection"
        return 1
    fi

    if [[ -n "$TRUSTED_NETWORKS" ]]; then
        for entry in $TRUSTED_NETWORKS; do
            local trusted_ssid="${entry%%|*}"
            local trusted_bssid="${entry##*|}"
            if [[ "$current_ssid" == "$trusted_ssid" && "$current_bssid" == "${trusted_bssid^^}" ]]; then
                log "[Network] Trusted WiFi: $current_ssid ($current_bssid)"
                return 0
            fi
        done
    fi

    log "[Network] Unknown WiFi: $current_ssid ($current_bssid)"
    return 1
}

# =============================================================================
# GUARD EVALUATION
# =============================================================================
log "lock event received"

GUARD_EXIT=2  # default: skip

# --- 1. Lock check (abort immediately if already unlocked) -------------------
if ! is_screen_locked; then
    log "Screen not locked — skipping"
    echo "$GUARD_EXIT" > "$GUARD_FILE"
    exit 0
fi

# --- 2. Power guard ----------------------------------------------------------
if ! check_power; then
    log "Power insufficient — skipping"
    echo "$GUARD_EXIT" > "$GUARD_FILE"
    exit 0
fi

# --- 3. Network trust guard --------------------------------------------------
if check_network_trust; then
    log "Trusted network — full run (exit 0)"
    GUARD_EXIT=0
else
    log "Untrusted network — analyze-only (exit 1)"
    GUARD_EXIT=1
fi

# --- 4. Final lock re-check (screen might have unlocked during checks) -------
if ! is_screen_locked; then
    log "Screen unlocked during guard checks — aborting"
    echo "2" > "$GUARD_FILE"
    exit 0
fi

# --- Write guard result and start dispatcher ----------------------------------
echo "$GUARD_EXIT" > "$GUARD_FILE"
log "Guards passed (exit $GUARD_EXIT) — starting dispatcher"

# Start opencode-background.service (tolerant of absence)
systemctl --user start opencode-background.service 2>/dev/null && \
  log "opencode-background.service started" || \
  log "opencode-background.service start failed"
