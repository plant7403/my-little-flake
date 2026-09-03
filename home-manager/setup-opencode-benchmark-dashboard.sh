#!/usr/bin/env bash
# Setup script for opencode-benchmark-dashboard
# Requires: bun, opencode CLI in PATH
#
# Installed to ~/.local/share/scripts/setup-opencode-benchmark-dashboard.sh by home-manager
#
# Usage:
#   bash ~/.local/share/scripts/setup-opencode-benchmark-dashboard.sh
#   cd ~/.local/share/opencode-benchmark-dashboard
#   bun run dashboard          # WARNING: default port collides with opencode serve :3000 — run on a different port (e.g. bun run dashboard -- --port 3001) or stop opencode-web first
#   bun run answer -m "opencode/<model>"
#   bun run evaluate -m "opencode/<model>"

set -euo pipefail

REPO_URL="https://github.com/grigio/opencode-benchmark-dashboard.git"
INSTALL_DIR="${HOME}/.local/share/opencode-benchmark-dashboard"

if ! command -v bun &>/dev/null; then
  echo "ERROR: bun not found in PATH"
  echo "Install via: nix profile install nixpkgs#bun"
  exit 1
fi

if ! command -v opencode &>/dev/null; then
  echo "WARNING: opencode CLI not found in PATH"
  echo "The dashboard will work, but answer/evaluate commands need opencode."
fi

if [ -d "$INSTALL_DIR" ]; then
  echo "Directory $INSTALL_DIR already exists. Updating..."
  cd "$INSTALL_DIR"
  git pull
else
  echo "Cloning to $INSTALL_DIR..."
  mkdir -p "$(dirname "$INSTALL_DIR")"
  git clone "$REPO_URL" "$INSTALL_DIR"
  cd "$INSTALL_DIR"
fi

echo "Installing dependencies..."
bun install

echo ""
echo "Setup complete! Usage:"
echo "  cd $INSTALL_DIR"
echo "  bun run dashboard                # WARNING: default port collides with opencode serve :3000 — run on a different port (e.g. bun run dashboard -- --port 3001) or stop opencode-web first"
echo "  bun run answer -m 'opencode/<model>'  # generate answers"
echo "  bun run evaluate -m 'opencode/<model>' # evaluate answers"
echo ""
echo "Prompts go in: $INSTALL_DIR/prompts/"
echo "Expected answers go in: $INSTALL_DIR/prompts-answers/"
