#!/usr/bin/env bash
# opencode-rotator bootstrap for the low-storage box (second container next to nix-builder).
# Run on the TARGET machine:  bash bootstrap-opencode-rotator.sh
# Mirrors docker/nix-builder/bootstrap-nix-builder.sh (SSD autodiscovery, data-root
# check, env-file token pattern, pull + recreate, 90s tunnel-status wait).
# No host ports published; all access arrives via the Cloudflare tunnel to :8000.
set -euo pipefail

SSD=/media/egkuznet/External
IMAGE=ttl.sh/opencode-rotator-XXXX:48h
NAME=opencode-rotator

if [ ! -d "$SSD" ]; then
  echo "FATAL: SSD not mounted at $SSD" >&2
  exit 1
fi

DOCKERDATA="$(python3 -c "import json,os;p=os.path.expanduser('~/.config/docker/daemon.json');print(json.load(open(p)).get('data-root',''))" 2>/dev/null || true)"
if [ -z "$DOCKERDATA" ]; then
  echo "FATAL: docker data-root not set (nix-builder bootstrap should have set it)" >&2
  exit 1
fi
mkdir -p "$DOCKERDATA"

STATEDIR=""
for d in "$SSD"/*/; do
  if [ -f "${d}opencode-rotator.env" ] || [ -f "${d}metrics.db" ]; then STATEDIR="$d"; break; fi
done
if [ -z "$STATEDIR" ]; then
  STATEDIR="$SSD/opencode-rotator-state"
fi
mkdir -p "$STATEDIR"
chmod 700 "$STATEDIR"

if [ ! -f "$STATEDIR/opencode-rotator.env" ]; then
  printf '# Real keys live HERE, never in the image.\n# TUNNEL_TOKEN=<cloudflare-named-tunnel-token>\n' > "$STATEDIR/opencode-rotator.env"
  chmod 600 "$STATEDIR/opencode-rotator.env"
  echo "wrote template $STATEDIR/opencode-rotator.env — fill TUNNEL_TOKEN before first named run."
fi
chmod 600 "$STATEDIR/opencode-rotator.env"

# Optional WARP acceleration: needs /dev/net/tun + NET_ADMIN. The container
# starts fine WITHOUT these flags (proxy serves direct); add them only if
# the host allows.
TUN_ARGS=()
if [ -e /dev/net/tun ]; then
  TUN_ARGS=(--device /dev/net/tun --cap-add NET_ADMIN)
  echo "tun device present: container gets NET_ADMIN for WARP."
else
  echo "no /dev/net/tun: container runs without WARP (direct egress)."
fi

docker pull "$IMAGE"
docker rm -f "$NAME" 2>/dev/null || true
docker run -d --name "$NAME" --restart unless-stopped \
  --env-file "$STATEDIR/opencode-rotator.env" \
  "${TUN_ARGS[@]}" \
  -v "$STATEDIR:/rotator-state" "$IMAGE"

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
echo 'Proxy :8000 via tunnel; control :8001 stays loopback-only inside.'
echo 'Activity: docker logs opencode-rotator'
echo '================================================================'
