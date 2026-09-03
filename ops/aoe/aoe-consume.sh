#!/usr/bin/env bash
set -euo pipefail

# Consume a victim session by a survivor (worktree takeover path).
# Usage: aoe-consume.sh <survivor-id-or-title> <victim-id-or-title>

SURVIVOR=${1:?"surviver required"}
VICTIM=${2:?"victim required"}

AOE=${AOE:-$(command -v aoe || true)}
[ -z "$AOE" ] && { echo "aoe not on PATH"; exit 1; }

echo "===> capture victim output"
$AOE session capture "$VICTIM" -n 200 --strip-ansi > /tmp/victim-capture.txt

echo "===> worktree info"
$AOE worktree info "$VICTIM" | tee /tmp/victim-worktree.txt

echo "===> ask survivor to absorb victim context"
$AOE send "$SURVIVOR" "Absorb session $VICTIM. Capture saved to /tmp/victim-capture.txt. Worktree info in /tmp/victim-worktree.txt. List files and propose next steps."
