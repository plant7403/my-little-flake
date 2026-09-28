#!/usr/bin/env bash
# rebuild-watch.sh — start nixos-rebuild-agent and poll until it lands.
# Usage: scripts/rebuild-watch.sh [interval_seconds]
# Prints the Done line (new generation store path) or the failure tail.
# Learned 2026-09-24 (h8d0/hass/rj0n): identical journalctl poll loop, 5+ rebuilds.
set -u
INTERVAL="${1:-45}"
sudo -n systemctl start nixos-rebuild-agent
while true; do
  st="$(systemctl is-active nixos-rebuild-agent 2>&1 | tr -d '\n')"
  echo "=== $(date +%H:%M:%S) $st ==="
  if [ "$st" != "activating" ] && [ "$st" != "active" ]; then
    journalctl -u nixos-rebuild-agent -n 6 --no-pager | tail -n 6
    [ "$st" = "inactive" ] && exit 0
    exit 1
  fi
  sleep "$INTERVAL"
done
