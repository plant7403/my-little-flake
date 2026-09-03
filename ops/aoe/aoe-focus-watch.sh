#!/usr/bin/env bash
set -euo pipefail

# Watch AoE for urgent/attention sessions and optionally auto-attach.
# Defaults: passive notifications + auto-focus ONLY when urgent==1.
# Env:
#   AOE= aoe command (auto-detected)
#   AUTO_ATTACH=1 to auto tmux switch-client when urgent==1

AUTO_ATTACH=${AUTO_ATTACH:-1}
AOE=${AOE:-$(command -v aoe || true)}
[ -z "$AOE" ] && { echo "aoe not on PATH"; exit 1; }

while true; do
  status_json=$($AOE status --json)
  waiting=$(echo "$status_json" | jq -r '.waiting // 0')
  running=$(echo "$status_json" | jq -r '.running // 0')

  if [ "${waiting}" -gt 0 ] || [ "${running}" -gt 0 ]; then
    # pick first urgent/error/red
    urgent_id=$(echo "$status_json" | jq -r '
      .sessions[]
      | select(
          (.status == "Waiting" or .status == "Error")
          and ((.color == "red") or (.urgent == true) or (.status == "Error"))
        )
      | .id
    ' | head -n 1 || true)

    if [ -n "$urgent_id" ]; then
      # passive signal
      $AOE session color "$urgent_id" red || true
      # best-effort audible cue if configured
      ($AOE sounds test attention >/dev/null 2>&1 || true)

      if [ "$AUTO_ATTACH" = "1" ]; then
        # auto-focus only for urgent/error-red
        tmux has-session -t "$urgent_id" 2>/dev/null && tmux switch-client -t "$urgent_id" || $AOE session attach "$urgent_id" || true
      fi
    fi
  fi

  sleep 15
done
