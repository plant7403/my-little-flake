#!/usr/bin/env bash
set -euo pipefail

# Overseer loop: polls AoE + captures + summarizes + can forward tasks via send.
# Usage: aoe-overseer-loop.sh <project-path> [worker-title...]
# Example: aoe-overseer-loop.sh /workspace/my-little-flake-worktrees/wu worker1 worker2

PROJECT=${1:?"project path required"}
shift

AOE=${AOE:-$(command -v aoe || true)}
[ -z "$AOE" ] && { echo "aoe not on PATH"; exit 1; }

OVERSEER_T="overseer-$(date +%s)"
$AOE add "$PROJECT" -t "$OVERSEER_T" -c "opencode" -l
sleep 2

while true; do
  json=$($AOE status --json)
  waiting=$(echo "$json" | jq -r '.waiting // 0')
  running=$(echo "$json" | jq -r '.running // 0')
  if [ "$waiting" -eq 0 ] && [ "$running" -eq 0 ]; then
    echo "All idle"; break
  fi
  # Capture and feed digest to overseer session
  digest=$($AOE status --json | jq -c '.sessions[] | {id,title,status,color,urgent}')
  $AOE send "$OVERSEER_T" "Status digest: $digest"
  sleep 30
done
