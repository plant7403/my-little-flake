#!/bin/sh
# opencode-rotator entrypoint: rotator :8001 + proxy :8000 + warp (best-effort) + cloudflared tunnel.
# No sshd, no published host ports; all access arrives via the tunnel to :8000.
# State (metrics.db, proxies.txt, warp registration) persists in /rotator-state.
set -eu

export PATH="/root/.nix-profile/bin:/nix/var/nix/profiles/default/bin:/usr/local/bin:/bin:/usr/bin:$PATH"

mkdir -p /rotator-state /root/.config/opencode /app/rotator
touch "${PROXY_LIST_FILE:-/rotator-state/proxies.txt}"

# --- opencode provider config (mirrors tests/vms/rotator.nix activation script) ---
cat > /root/.config/opencode/opencode.jsonc <<'EOF'
{
  "$schema": "https://opencode.ai/config.json",
  "provider": {
    "opencode-zen-local": {
      "npm": "@ai-sdk/openai-compatible",
      "options": {
        "baseURL": "http://127.0.0.1:8000/v1",
        "apiKey": "any"
      },
      "name": "OpenCode Zen Local Proxy"
    }
  }
}
EOF
chmod 644 /root/.config/opencode/opencode.jsonc

# --- warp proxy-mode (best-effort): needs /dev/net/tun + warp-svc; skip cleanly without it ---
if [ -e /dev/net/tun ]; then
  echo "[rotator] /dev/net/tun present: attempting WARP proxy-mode on :40000..."
  (warp-cli --accept-tos registration new || true) 2>&1 | tail -n 2 || true
  warp-cli --accept-tos tunnel protocol set MASQUE 2>&1 | tail -n 1 || true
  warp-cli --accept-tos mode proxy 2>&1 | tail -n 1 || true
  warp-cli --accept-tos proxy port 40000 2>&1 | tail -n 1 || true
  (warp-cli --accept-tos connect 2>&1 | tail -n 2) || true
  if warp-cli --accept-tos status 2>/dev/null | grep -qi "connected"; then
    echo "[rotator] WARP connected (proxy :40000)."
  else
    echo "[rotator] WARP not connected — proxy serves direct (no egress rotation)."
  fi
else
  echo "[rotator] no /dev/net/tun — skipping WARP, proxy serves direct."
fi

# --- rotator control plane :8001 (restart loop) ---
(
while true; do
  echo "[rotator] starting rotator.py (control :8001)..."
  python3 /app/rotator/rotator.py || echo "[rotator] rotator.py exited ($?), restarting in 5s..."
  sleep 5
done
) &

# --- wait for control plane before starting proxy ---
# Upstream has no / route (only /health, /rotate, /status); probe /health.
for _ in $(seq 1 30); do
  if curl -fs --max-time 2 http://127.0.0.1:8001/health >/dev/null 2>&1; then break; fi
  sleep 1
done

# --- proxy server :8000 (restart loop) ---
(
while true; do
  echo "[rotator] starting server.py (proxy :8000)..."
  python3 /app/rotator/server.py || echo "[rotator] server.py exited ($?), restarting in 5s..."
  sleep 5
done
) &

# --- readiness wait (proxy unit needs seconds after start) ---
for _ in $(seq 1 30); do
  if curl -fs --max-time 2 http://127.0.0.1:8000/metrics >/dev/null 2>&1; then break; fi
  sleep 1
done
if curl -fs --max-time 5 http://127.0.0.1:8000/metrics >/dev/null 2>&1; then
  echo "[rotator] proxy :8000 reachable (/metrics OK)."
else
  echo "[rotator] WARNING: proxy :8000 not reachable yet — tunnel still starts, check logs."
fi

echo '================================================================'
echo ' opencode-rotator up: proxy :8000, control :8001 (loopback-only).'
echo ' NOTE: the quick-tunnel URL changes on every container restart.'
echo '================================================================'

# Tunnel: named (stable) when TUNNEL_TOKEN is set, else ephemeral quick tunnel.
if [ -n "${TUNNEL_TOKEN:-}" ]; then
  echo 'tunnel mode: named (stable hostname from Cloudflare dashboard).'
  exec cloudflared tunnel --no-autoupdate --protocol http2 run --token "$TUNNEL_TOKEN"
fi
echo 'tunnel mode: ephemeral quick tunnel (URL below changes every restart).'
exec cloudflared tunnel --url http://localhost:8000 --protocol http2
