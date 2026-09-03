#!/usr/bin/env bash
set -euo pipefail

echo "==> Agent of Empires (aoe) trial setup check"
command -v tmux >/dev/null || { echo "ERROR: tmux is required"; exit 1; }
command -v jq >/dev/null  || { echo "ERROR: jq is required"; exit 1; }

# Prefer nix runner, fallback to local binary if present
if command -v nix >/dev/null; then
  AOE_RUN="nix run github:agent-of-empires/agent-of-empires#aoe-with-web --"
else
  if command -v aoe >/dev/null; then
    AOE_RUN="aoe"
  else
    echo "nix not found, aoe not found"
    echo "Install Nix (user):"
    echo "  sh <(curl -L https://nixos.org/nix/install) --daemon"
    echo "then retry this script, or build/install aoe-with-web separately."
    exit 1
  fi
fi

$AOE_RUN --help >/dev/null
$AOE_RUN agents
echo "===> aoe ready via: $AOE_RUN"
