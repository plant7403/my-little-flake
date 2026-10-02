#!/usr/bin/env bash
# nix-builder bootstrap v2 for the low-storage box.
# Run on the TARGET machine:  bash bootstrap-nix-builder.sh
# Self-locating: finds the SSD state dir (host keys) and docker data-root.
# Uses image v3 (named-tunnel mode + docker-logs activity monitor).
# If a TUNNEL_TOKEN file exists in the state dir, the container runs named
# (stable hostname); otherwise it runs an ephemeral quick tunnel.
set -euo pipefail

SSD=/media/egkuznet/External
IMAGE=ttl.sh/nix-b-2f8m4q:48h
NAME=nix-builder

if [ ! -d "$SSD" ]; then
  echo "FATAL: SSD not mounted at $SSD" >&2
  exit 1
fi

DOCKERDATA="$(python3 -c "import json,os;p=os.path.expanduser('~/.config/docker/daemon.json');print(json.load(open(p)).get('data-root',''))" 2>/dev/null || true)"
if [ -z "$DOCKERDATA" ]; then
  DOCKERDATA="$SSD/docker-data"
  mkdir -p ~/.config/docker
  cp ~/.config/docker/daemon.json ~/.config/docker/daemon.json.bak 2>/dev/null || true
  printf '{"data-root": "%s"}\n' "$DOCKERDATA" > ~/.config/docker/daemon.json
  systemctl --user restart docker
  sleep 3
fi
mkdir -p "$DOCKERDATA"

STATEDIR=""
for d in "$SSD"/*/; do
  if [ -f "${d}ssh/ssh_host_ed25519_key" ] || [ -f "${d}nix-builder-token.env" ]; then STATEDIR="$d"; break; fi
done
if [ -z "$STATEDIR" ]; then
  STATEDIR="$SSD/nix-builder-state"
fi
mkdir -p "$STATEDIR" "$STATEDIR/ssh"

ROOTDIR="$(docker info --format '{{.DockerRootDir}}')"
echo "DockerRootDir = $ROOTDIR"
if [ "$ROOTDIR" != "$DOCKERDATA" ]; then
  echo "FATAL: data-root did not take effect (want $DOCKERDATA)" >&2
  exit 1
fi

TOKEN_ARGS=()
if [ "${MODE:-}" = "quick" ]; then
  echo "MODE=quick: ephemeral quick tunnel even though a token file exists."
elif [ -f "$STATEDIR/nix-builder-token.env" ]; then
  chmod 600 "$STATEDIR/nix-builder-token.env"
  TOKEN_ARGS=(--env-file "$STATEDIR/nix-builder-token.env")
  echo "tunnel token present: container will run NAMED (stable hostname)."
else
  echo "no tunnel token: container will run an EPHEMERAL quick tunnel."
fi

docker pull "$IMAGE"
docker rm -f "$NAME" 2>/dev/null || true
docker run -d --name "$NAME" --restart unless-stopped \
  "${TOKEN_ARGS[@]}" \
  -v "$STATEDIR:/builder-state" "$IMAGE"

echo 'Waiting for tunnel status (up to 90s)...'
for _ in $(seq 1 18); do
  if docker logs "$NAME" 2>&1 | grep -q 'tunnel mode: named'; then
    echo 'NAMED tunnel starting (stable hostname from Cloudflare dashboard).'
    docker logs "$NAME" 2>&1 | tail -n 4
    break
  fi
  URL="$(docker logs "$NAME" 2>&1 | grep -oE 'https://[a-z-]+\.trycloudflare\.com' | head -1 || true)"
  if [ -n "$URL" ]; then
    echo "QUICK TUNNEL URL (type this back into chat on stellar):"
    echo "  $URL"
    break
  fi
  sleep 5
done
echo '================================================================'
echo 'Activity is visible anytime with: docker logs nix-builder'
echo '================================================================'
