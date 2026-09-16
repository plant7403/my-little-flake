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
#   - KDE kdialog popup with pause option during grace period
#   - PAM authentication for pause (uses your login password)
#   - Auto-resume monitoring after BT reconnect
#
# Dependencies: bash, bluez, iw, wirelesstools, iproute2, iputils,
#               libnotify, kdialog, pamtester
# =============================================================================

# --- Configuration -----------------------------------------------------------
# All personal values are read from environment (set in bt_lock.nix).
# Defaults below are safe placeholders; the Nix module overrides them.

# MAC address of your phone (get it with: bluetoothctl devices)
BT_DEVICE_MAC="${BT_DEVICE_MAC:-00:00:00:00:00:00}"

# Network interface names (find yours with: ip link show)
WLAN_INTERFACE="${WLAN_INTERFACE:-wlp0s20f3}"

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

# Timing
CHECK_INTERVAL=20        # Seconds between each BT check
BT_MISS_HOME=4           # Misses before lock on trusted network (2 × 5s = 10s)
BT_MISS_HOME_DIALOG=4    # Misses if pause dialog is open (4 × 5s = 20s total)
BT_MISS_AWAY=2           # Misses before lock on unknown network (immediate)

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

is_trusted_network() {
    if is_trusted_lan; then
        log "[Context] Trusted network via LAN (Router MAC verified)"
        return 0
    fi
    if is_trusted_wlan; then
        log "[Context] Trusted network via WiFi (SSID + BSSID verified)"
        return 0
    fi
    log "[Context] Unknown/no network — locking immediately"
    return 1
}

is_bt_device_present() {
    bluetoothctl info "$BT_DEVICE_MAC" 2>/dev/null | grep -q "Connected: yes"
}

is_screen_locked() {
    loginctl show-session "$(loginctl | awk "/$SYSTEM_USER/ {print \$1; exit}")" \
        --property=LockedHint --value 2>/dev/null | grep -q "yes"
}

lock_screen() {
    log ">>> LOCKING SCREEN <<<"
    notify "🔒 Screen locked" "Phone was not in range."
    loginctl lock-session
}

kill_dialog() {
    if [[ -f "$DIALOG_PID_FILE" ]]; then
        local pid
        pid=$(cat "$DIALOG_PID_FILE")
        kill "$pid" 2>/dev/null
        rm -f "$DIALOG_PID_FILE"
    fi
}

show_pause_dialog() {
    rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
    (
        if kdialog \
            --title "⚠️ BT Proximity Lock" \
            --yesno "Your phone was not found.\nScreen will lock in ~10 seconds.\n\nDo you want to pause monitoring?" \
            --yes-label "⏸️ Pause" \
            --no-label "Lock anyway" \
            2>/dev/null; then
            # User clicked Pause — ask for password
            local password
            password=$(kdialog \
                --title "BT Lock — Authentication" \
                --password "Enter your login password to pause monitoring:" \
                2>/dev/null)
            if [[ -n "$password" ]] && echo "$password" | pamtester login "$SYSTEM_USER" authenticate 2>/dev/null; then
                log "[Pause] Password correct — setting pause flag"
                touch "$PAUSE_FLAG"
            else
                log "[Pause] Wrong password or cancelled — locking immediately"
                touch "$PAUSE_FLAG.fail"
            fi
        fi
    ) &
    echo $! > "$DIALOG_PID_FILE"
    log "[Dialog] Pause dialog opened (PID: $!) — +10s extra time"
}

pause_until_bt_reconnect() {
    log "[Paused] Monitoring paused — waiting for BT reconnect..."
    notify "⏸️ Monitoring paused" "Will resume automatically when your phone reconnects."
    while ! is_bt_device_present; do
        sleep 3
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
    while ! is_bt_device_present; do
        sleep 3
        log "[Waiting] BT not yet connected..."
    done
    log "[Ready] Phone connected — monitoring starts."
    notify "▶️ Monitoring active" "Phone detected. BT Proximity Lock is watching again."
}

# --- Main loop ---------------------------------------------------------------

log "bt-proximity-lock started."
log "Watching BT device: $BT_DEVICE_MAC"

# Wait for initial BT connection before starting
if ! is_bt_device_present; then
    log "[Start] Waiting for initial BT connection..."
    while ! is_bt_device_present; do sleep 3; done
    log "[Start] Phone connected — monitoring begins."
fi

missed=0
dialog_open=false

while true; do
    if is_bt_device_present; then
        if [[ $missed -gt 0 ]]; then
            log "Phone found again. Counter reset."
            kill_dialog
            rm -f "$PAUSE_FLAG" "$PAUSE_FLAG.fail"
            dialog_open=false
        fi
        missed=0
    else
        missed=$((missed + 1))

        # Dynamic threshold: higher when pause dialog is open
        if is_trusted_network; then
            if [[ "$dialog_open" == true ]]; then
                threshold=$BT_MISS_HOME_DIALOG
                context="Trusted network — dialog open (+10s)"
            else
                threshold=$BT_MISS_HOME
                context="Trusted network — 10s grace period"
            fi
        else
            threshold=$BT_MISS_AWAY
            context="Unknown network — immediate"
        fi

        log "Phone not found ($missed/$threshold) [$context]"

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

    # Wait CHECK_INTERVAL seconds, but check pause flag every second
    for ((i=0; i<CHECK_INTERVAL; i++)); do
        if [[ -f "$PAUSE_FLAG" || -f "$PAUSE_FLAG.fail" ]]; then
            break
        fi
        sleep 1
    done
done
