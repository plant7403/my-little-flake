#!/usr/bin/env bash
# =============================================================================
# bt-proximity-lock.sh
#
# Automatically locks your screen when your phone (paired via Bluetooth)
# is no longer in range. Context-aware: trusted networks (home) allow a
# grace period, unknown networks (coffee shop, office) lock immediately.
#
# Features:
#   - Bluetooth proximity detection
#   - Trusted network verification (SSID + BSSID to prevent Evil Twin attacks)
#   - LAN trust via Router MAC (ARP-based)
#   - zenity (GTK) popup with pause option during grace period
#   - PAM authentication for pause (uses your login password)
#   - Auto-resume monitoring after BT reconnect
#
# Dependencies: bash, bluez, iw, wirelesstools, iproute2, iputils,
#               libnotify, zenity, pamtester, util-linux (rfkill)
# =============================================================================

# --- Configuration -----------------------------------------------------------
# All personal values are read from environment (set in bt_lock.nix).
# Defaults below are safe placeholders; the Nix module overrides them.

# MAC address of your phone (get it with: bluetoothctl devices)
BT_DEVICE_MAC="${BT_DEVICE_MAC:-00:00:00:00:00:00}"

# Network interface names (find yours with: ip link show)
WLAN_INTERFACE="${WLAN_INTERFACE:-wlp0s20f3}"

# Wired interface for LAN trust (empty on this laptop: no wired NIC).
LAN_INTERFACE="${LAN_INTERFACE:-}"

# Your Linux username
SYSTEM_USER="${SYSTEM_USER:-$(whoami)}"

# Trusted WiFi networks: "SSID|BSSID" pairs (get BSSID with: iw dev wlan0 link)
# Both SSID and BSSID must match to prevent Evil Twin attacks
# Format: space-separated "SSID|BSSID" entries
TRUSTED_NETWORKS_TRIPLE="${TRUSTED_NETWORKS:-}"
TRUSTED_NETWORKS=()
if [[ -n "$TRUSTED_NETWORKS_TRIPLE" ]]; then
    IFS=' ' read -ra TRUSTED_NETWORKS <<< "$TRUSTED_NETWORKS_TRIPLE"
fi

# Trusted LAN: Router IP + MAC (get MAC with: arp -n <router-ip>)
TRUSTED_ROUTER_IP="${TRUSTED_ROUTER_IP:-192.168.1.1}"
TRUSTED_ROUTER_MAC="${TRUSTED_ROUTER_MAC:-AA:BB:CC:DD:EE:FF}"

# Timing (CHECK_INTERVAL=20s between checks)
CHECK_INTERVAL=20        # Seconds between each BT check
BT_MISS_HOME=4           # Misses before lock on trusted network (4 x 20s = ~80s grace)
BT_MISS_HOME_DIALOG=6    # Extended budget while pause dialog is open (~100s to answer)
BT_MISS_AWAY=2           # Misses before lock on unknown network (2 x 20s = ~40s)

# A manual pause expires after this long (30 min); monitoring then re-arms
# so a forgotten pause can't leave the machine unguarded. Fail-closed.
PAUSE_MAX_WAIT="${PAUSE_MAX_WAIT:-1800}"

# Temp files — use XDG_RUNTIME_DIR (per-user, cleaned on logout) instead of /tmp
XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
PAUSE_FLAG="$XDG_RUNTIME_DIR/bt-lock-pause"
DIALOG_PID_FILE="$XDG_RUNTIME_DIR/bt-lock-dialog.pid"

# --- Helper functions --------------------------------------------------------

log() { echo "[$(date '+%H:%M:%S')] $*"; }

notify() {
    notify-send -a "BT Lock" -i security-low "$1" "$2" 2>/dev/null || true
}

is_trusted_lan() {
    # No wired NIC on this laptop (LAN_INTERFACE empty) — skip, don't
    # probe a nonexistent interface on every check.
    [[ -z "${LAN_INTERFACE:-}" ]] && return 1

    # Check if LAN interface is up
    local iface_up
    iface_up=$(ip link show "$LAN_INTERFACE" 2>/dev/null | grep -c "state UP")
    [[ "$iface_up" -eq 0 ]] && return 1

    # Verify router MAC via ARP (prevents spoofing)
    local router_mac
    router_mac=$(arp -n "$TRUSTED_ROUTER_IP" 2>/dev/null | awk 'NR==2 {print toupper($3)}')

    # If ARP cache is empty, ping once to populate it
    if [[ -z "$router_mac" || "$router_mac" == "<INCOMPLETE>" ]]; then
        ping -c 1 -W 1 -I "$LAN_INTERFACE" "$TRUSTED_ROUTER_IP" &>/dev/null
        router_mac=$(arp -n "$TRUSTED_ROUTER_IP" 2>/dev/null | awk 'NR==2 {print toupper($3)}')
    fi

    [[ "${router_mac^^}" == "${TRUSTED_ROUTER_MAC^^}" ]]
}

is_trusted_wlan() {
    local current_ssid current_bssid
    current_ssid=$(iwgetid "$WLAN_INTERFACE" -r 2>/dev/null)
    current_bssid=$(iw dev "$WLAN_INTERFACE" link 2>/dev/null | awk '/Connected to/ {print toupper($3)}')

    [[ -z "$current_ssid" || -z "$current_bssid" ]] && return 1

    for entry in "${TRUSTED_NETWORKS[@]}"; do
        local trusted_ssid="${entry%%|*}"
        local trusted_bssid="${entry##*|}"
        if [[ "$current_ssid" == "$trusted_ssid" && "$current_bssid" == "${trusted_bssid^^}" ]]; then
            return 0
        fi
    done
    return 1
}

is_trusted_network_quiet() {
    is_trusted_lan || is_trusted_wlan
}

is_trusted_network() {
    if is_trusted_lan; then
        log "[Context] Trusted network via LAN (Router MAC verified)"
        return 0
    fi
    if is_trusted_wlan; then
        log "[Context] Trusted network via WiFi (SSID + BSSID verified)"
        return 0
    fi
    log "[Context] Unknown/no network — strict mode"
    return 1
}

is_bt_device_present() {
    bluetoothctl info "$BT_DEVICE_MAC" 2>/dev/null | grep -q "Connected: yes"
}

# Asleep-but-nearby: GATT drops when the phone sleeps, but the radio still
# hears its advertisements and BlueZ caches the latest RSSI in `info`.
# A cached RSSI means the phone is within radio range. Trusted networks only:
# outside, stay strict (fail closed) since a stale cache would delay locking.
is_bt_device_recently_seen() {
    bluetoothctl info "$BT_DEVICE_MAC" 2>/dev/null | grep -qE "^[[:space:]]*RSSI: -[0-9]+"
}

# One-line radio state for miss logs (helps tune thresholds later).
bt_state_summary() {
    local info conn rssi powered
    powered=$(bluetoothctl show 2>/dev/null | awk '/Powered:/ {print $2; exit}')
    info=$(bluetoothctl info "$BT_DEVICE_MAC" 2>/dev/null)
    conn=$(echo "$info" | awk -F': ' '/Connected:/ {print $2; exit}')
    rssi=$(echo "$info" | awk '/RSSI:/ {print $2 $3; exit}')
    echo "[radio powered=${powered:-?} connected=${conn:-?} rssi=${rssi:-none}]"
}

# Radio self-heal: the proximity lock is blind with the controller off
# (the power lane boots it off by policy; suspend/resume can also drop
# it). Power it back on when needed and say so loudly; never silently
# assume it stays on. Desktop notifications fire on transition only.
RADIO_OFF_NOTIFIED=false

ensure_bt_powered() {
    local show powered
    show=$(bluetoothctl show 2>&1)
    if echo "$show" | grep -q "No default controller"; then
        log "[Radio] No Bluetooth controller found (bluetoothd down?) — proximity lock is blind."
        if [[ "$RADIO_OFF_NOTIFIED" != true ]]; then
            notify "📻 No Bluetooth controller" "Is bluetoothd running? Proximity lock is blind."
            RADIO_OFF_NOTIFIED=true
        fi
        return 1
    fi
    powered=$(echo "$show" | awk '/Powered:/ {print $2; exit}')
    if [[ "$powered" == "yes" ]]; then
        RADIO_OFF_NOTIFIED=false
        return 0
    fi
    log "[Radio] Controller off (was: ${powered:-unknown}) — attempting power on."
    if [[ "$RADIO_OFF_NOTIFIED" != true ]]; then
        notify "📻 Bluetooth radio was off" "Powering it back on for proximity lock."
        RADIO_OFF_NOTIFIED=true
    fi
    rfkill unblock bluetooth 2>/dev/null || true
    bluetoothctl power on 2>/dev/null || true
    sleep 2
    powered=$(bluetoothctl show 2>/dev/null | awk '/Powered:/ {print $2; exit}')
    if [[ "$powered" == "yes" ]]; then
        log "[Radio] Controller powered on."
        return 0
    fi
    log "[Radio] Still off after power-on attempt — proximity lock is blind."
    return 1
}

is_screen_locked() {
    # Prefer the service's own session; fall back to first match for
    # manual runs outside systemd (where XDG_SESSION_ID is unset).
    local session="${XDG_SESSION_ID:-}"
    if [[ -z "$session" ]]; then
        session=$(loginctl | awk "/$SYSTEM_USER/ {print \$1; exit}")
    fi
    [[ -n "$session" ]] && loginctl show-session "$session" \
        --property=LockedHint --value 2>/dev/null | grep -q "yes"
}

lock_screen() {
    log ">>> LOCKING SCREEN <<<"
    notify "🔒 Screen locked" "Phone was not in range."
    # Scope to our own session (bare `lock-session` means "caller's
    # session", which is ambiguous for a background user service).
    local session="${XDG_SESSION_ID:-}"
    if [[ -n "$session" ]]; then
        loginctl lock-session "$session" 2>/dev/null || loginctl lock-session
    else
        loginctl lock-session
    fi
}

kill_dialog() {
    if [[ -f "$DIALOG_PID_FILE" ]]; then
        local pid
        pid=$(cat "$DIALOG_PID_FILE")
        kill "$pid" 2>/dev/null
        rm -f "$DIALOG_PID_FILE"
    fi
    # The pidfile holds the wrapper subshell; the zenity grandchild can
    # outlive it, so sweep by pattern too.
    pkill -f 'zenity.*BT Lock' 2>/dev/null || true
}

show_pause_dialog() {
    rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
    (
        if zenity \
            --question \
            --title "BT Proximity Lock" \
            --text $'Your phone was not found.\nScreen will lock in ~100 seconds.\n\nDo you want to pause monitoring?' \
            --ok-label "Pause monitoring" \
            --cancel-label "Lock now" \
            2>/dev/null; then
            # User clicked Pause — ask for password (system GTK prompt)
            local password pam_rc
            password=$(zenity \
                --password \
                --title "BT Lock — Authentication" \
                --text "Enter your login password to pause monitoring:" \
                2>/dev/null)
            if [[ -n "$password" ]]; then
                echo "$password" | pamtester login "$SYSTEM_USER" authenticate 2>/dev/null
                pam_rc=$?
            else
                pam_rc=1
            fi
            unset password
            if [[ $pam_rc -eq 0 ]]; then
                log "[Pause] Password correct — setting pause flag"
                touch "$PAUSE_FLAG"
            else
                log "[Pause] Auth failed (pamtester exit $pam_rc) — locking immediately"
                touch "$PAUSE_FLAG.fail"
            fi
        fi
    ) &
    echo $! > "$DIALOG_PID_FILE"
    log "[Dialog] Pause dialog opened (PID: $!) — extended miss budget applies"
}

pause_until_bt_reconnect() {
    log "[Paused] Monitoring paused — waiting for BT reconnect..."
    notify "⏸️ Monitoring paused" "Will resume automatically when your phone reconnects."
    local waited=0
    while ! is_bt_device_present; do
        ensure_bt_powered || true
        sleep 3
        waited=$((waited + 3))
        if [[ $waited -ge $PAUSE_MAX_WAIT ]]; then
            log "[Paused] Pause expired after ${PAUSE_MAX_WAIT}s — re-arming."
            notify "⏸️ Pause expired" "Monitoring re-armed."
            return 0
        fi
    done
    log "[Paused] Phone reconnected — monitoring resumed."
    notify "▶️ Monitoring active" "Phone detected. BT Proximity Lock is watching again."
}

wait_for_bt_reconnect_after_lock() {
    log "[Waiting] Screen locked — waiting for manual login..."
    while is_screen_locked; do
        sleep 2
    done
    log "[Waiting] Logged in — waiting for BT reconnect..."
    notify "🔓 Logged in" "Waiting for phone to reconnect..."
    local waits=0
    while ! is_bt_device_present; do
        ensure_bt_powered || true
        sleep 3
        waits=$((waits + 1))
        (( waits % 20 == 0 )) && log "[Waiting] BT not yet connected... (${waits}x3s)"
    done
    log "[Ready] Phone connected — monitoring starts."
    notify "▶️ Monitoring active" "Phone detected. BT Proximity Lock is watching again."
}

# --- Main loop ---------------------------------------------------------------

log "bt-proximity-lock started."
log "Watching BT device: $BT_DEVICE_MAC"

# One-time cleanup: kill dialogs leaked by the retired kdialog backend.
pkill -f 'kdialog.*BT Proximity Lock' 2>/dev/null || true

# Wait for initial BT connection before starting
if ! is_bt_device_present; then
    log "[Start] Waiting for initial BT connection..."
    while ! is_bt_device_present; do ensure_bt_powered || true; sleep 3; done
    log "[Start] Phone connected — monitoring begins."
fi

missed=0
dialog_open=false

while true; do
    # Self-heal the radio first: all presence logic below is blind when off.
    ensure_bt_powered || true
    if is_bt_device_present; then
        if [[ $missed -gt 0 ]]; then
            log "Phone found again. Counter reset."
            kill_dialog
            rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
            dialog_open=false
        fi
        missed=0
    else
        # Asleep-but-nearby tolerance (trusted networks only, see helper).
        if is_trusted_network_quiet && is_bt_device_recently_seen; then
            if [[ $missed -gt 0 ]]; then
                log "Phone advertising nearby (asleep, GATT down) — counter reset."
                kill_dialog
                rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
                dialog_open=false
            fi
            missed=0
        else
            missed=$((missed + 1))

            # Dynamic threshold: higher when pause dialog is open
            if is_trusted_network; then
                trusted=true
            else
                trusted=false
            fi
            if [[ "$dialog_open" == true ]]; then
                threshold=$BT_MISS_HOME_DIALOG
                context="Pause dialog open (~100s to answer)"
            elif [[ "$trusted" == true ]]; then
                threshold=$BT_MISS_HOME
                context="Trusted network — ~80s grace period"
            else
                threshold=$BT_MISS_AWAY
                context="Unknown network — strict (~40s)"
            fi

            log "Phone not found ($missed/$threshold) [$context] $(bt_state_summary)"

            # Open pause dialog on first miss (trusted networks only)
            if [[ $missed -eq 1 && $threshold -gt 1 && "$dialog_open" == false ]]; then
                show_pause_dialog
                dialog_open=true
            fi

            # Pause flag set = password correct → pause monitoring
            if [[ -f "$PAUSE_FLAG" ]]; then
                log "[Pause] Confirmed — pausing monitoring."
                kill_dialog
                rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
                dialog_open=false
                missed=0
                pause_until_bt_reconnect
                continue
            fi

            # Fail flag = wrong password → lock immediately
            if [[ -f "$PAUSE_FLAG.fail" ]]; then
                log "[Pause] Wrong password — locking immediately!"
                kill_dialog
                rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
                dialog_open=false
                missed=0
                lock_screen
                wait_for_bt_reconnect_after_lock
                continue
            fi

            # Threshold reached → lock
            if [[ $missed -ge $threshold ]]; then
                kill_dialog
                rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
                dialog_open=false
                missed=0
                lock_screen
                wait_for_bt_reconnect_after_lock
            fi
        fi
    fi

    # Wait CHECK_INTERVAL seconds, but check pause flag every second
    for ((i=0; i<CHECK_INTERVAL; i++)); do
        if [[ -f "$PAUSE_FLAG" || -f "$PAUSE_FLAG.fail" ]]; then
            break
        fi
        sleep 1
    done
done
