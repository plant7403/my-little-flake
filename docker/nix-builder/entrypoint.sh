#!/bin/sh
# nix-builder entrypoint: sshd (port 22) + nix-daemon + cloudflared quick tunnel.
# No host ports published; all access arrives via the printed trycloudflare URL.
# State (host keys) persists in /builder-state — mount it as a volume.
set -eu

export PATH="/root/.nix-profile/bin:/root/.nix-profile/sbin:$PATH"

mkdir -p /run/sshd /root/.ssh /builder-state/ssh /etc/ssh
chmod 700 /root/.ssh

# --- persistent ssh host keys ---
if [ ! -f /builder-state/ssh/ssh_host_ed25519_key ]; then
  ssh-keygen -q -t ed25519 -N '' -f /builder-state/ssh/ssh_host_ed25519_key
  ssh-keygen -q -t rsa -b 3072 -N '' -f /builder-state/ssh/ssh_host_rsa_key
fi
cp -f /builder-state/ssh/ssh_host_ed25519_key     /etc/ssh/ssh_host_ed25519_key
cp -f /builder-state/ssh/ssh_host_ed25519_key.pub /etc/ssh/ssh_host_ed25519_key.pub
cp -f /builder-state/ssh/ssh_host_rsa_key         /etc/ssh/ssh_host_rsa_key
cp -f /builder-state/ssh/ssh_host_rsa_key.pub     /etc/ssh/ssh_host_rsa_key.pub
chmod 600 /etc/ssh/ssh_host_ed25519_key /etc/ssh/ssh_host_rsa_key

# --- builder key (rotate by recreating the container with a new value) ---
if [ -n "${BUILDER_SSH_PUBKEY:-}" ]; then
  printf '%s\n' "$BUILDER_SSH_PUBKEY" > /root/.ssh/authorized_keys
  chmod 600 /root/.ssh/authorized_keys
fi

# --- minimal sshd config: key-only root login ---
cat > /etc/ssh/sshd_config <<'EOF'
Port 22
PermitRootLogin prohibit-password
PasswordAuthentication no
PubkeyAuthentication yes
ChallengeResponseAuthentication no
UsePAM no
PermitUserEnvironment yes
LogLevel VERBOSE
Banner /etc/ssh/banner.txt
PidFile /run/sshd.pid
EOF
printf '%s\n' '************************************************************************' 'nix-builder worker: all sessions are logged, activity streams to docker logs.' 'unauthorized access is prohibited.' '************************************************************************' > /etc/ssh/banner.txt
chmod 644 /etc/ssh/banner.txt
printf 'PATH=/root/.nix-profile/bin:/root/.nix-profile/sbin:/nix/var/nix/profiles/default/bin:/usr/local/bin:/bin:/usr/bin\n' > /root/.ssh/environment
chmod 600 /root/.ssh/environment

# --- nix daemon (nixos/nix image does not auto-start it under plain docker) ---
[ -S /nix/var/nix/daemon-socket/socket ] || (nix-daemon >/tmp/nix-daemon.log 2>&1 &)

# openssh refuses to run via bare PATH lookup — resolve an absolute path first
[ -f /etc/passwd ] || printf 'root:x:0:0:root:/root:/bin/sh\n' > /etc/passwd
grep -q '^sshd:' /etc/passwd 2>/dev/null || printf 'sshd:x:74:74:privsep:/var/empty/sshd:/sbin/nologin\n' >> /etc/passwd
[ -f /etc/group ] || printf 'root:x:0:\n' > /etc/group
grep -q '^sshd:' /etc/group 2>/dev/null || printf 'sshd:x:74:\n' >> /etc/group
mkdir -p /var/empty/sshd && chmod 755 /var/empty/sshd
mkdir -p /usr/local/bin
for b in /root/.nix-profile/bin/*; do
  ln -sfn "$b" "/usr/local/bin/$(basename "$b")"
done
if [ -f /etc/shadow ]; then
  sed -i 's/^root:!/root:*/' /etc/shadow || true
fi
SSHD_BIN="$(command -v sshd || true)"
case "$SSHD_BIN" in
  /*) : ;;
  *) for d in /root/.nix-profile/sbin /nix/var/nix/profiles/default/sbin /usr/sbin; do
       [ -x "$d/sshd" ] && { SSHD_BIN="$d/sshd"; break; }
     done ;;
esac
[ -n "${SSHD_BIN:-}" ] && [ -x "$SSHD_BIN" ] || { echo "FATAL: sshd binary not found" >&2; exit 1; }
"$SSHD_BIN" -E /tmp/sshd.log
sleep 1
if ! { [ -f /run/sshd.pid ] && kill -0 "$(cat /run/sshd.pid)" 2>/dev/null; }; then
  echo "FATAL: sshd failed to start" >&2
  tail -n 20 /tmp/sshd.log 2>/dev/null || true
  exit 1
fi

echo '================================================================'
echo ' nix-builder up: sshd on :22, nix-daemon running.'
echo ' host key fingerprint:'
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
echo ' Connect from stellar with:'
echo '   ssh -o ProxyCommand="cloudflared access ssh --hostname <URL-HOST>" root@<URL-HOST>'
echo ' Quick-tunnel URL follows below (also visible via: docker logs <name>).'
echo ' NOTE: the URL changes on every container restart (ephemeral bootstrap).'
echo '================================================================'

# Tunnel: named (stable) when TUNNEL_TOKEN is set, else ephemeral quick tunnel.
# The stable hostname for a named tunnel is fixed in Cloudflare's dashboard,
# so stellar's config never rots. The quick tunnel prints a fresh URL each boot.
(
prev=0
while true; do
  active=0
  for d in /proc/[0-9]*/cmdline; do
    tr '\0' ' ' <"$d" 2>/dev/null | grep -qE '(nix-store --serve|nix-daemon|nix --extra|cc1plus|cc1 |clang|rustc|cargo |ghc |go build|javac|sshd: root@)' && active=$((active+1))
  done
  active=$((active-1))
  if [ "$active" -lt 0 ]; then active=0; fi
  if [ "$active" -gt 0 ] && [ "$prev" -eq 0 ]; then
    echo "[builder] tunnel session opened: starting work (load=$(cut -d' ' -f1 /proc/loadavg))"
  fi
  if [ "$active" -gt 0 ]; then
    jobs=$(ls -d /tmp/nix-build-* 2>/dev/null | head -n 3 | tr '\n' ' ')
    echo "[builder] working: load=$(cut -d' ' -f1 /proc/loadavg) procs=$active jobs: $jobs $(date -u +%H:%M:%S)"
    sleep 20
  else
    if [ "$prev" -gt 0 ]; then echo "[builder] tunnel sessions closed: idle (load=$(cut -d' ' -f1 /proc/loadavg))"; fi
    sleep 60
  fi
  prev=$active
done
) &
if [ -n "${TUNNEL_TOKEN:-}" ]; then
  echo 'tunnel mode: named (stable hostname from Cloudflare dashboard).'
  exec cloudflared tunnel --no-autoupdate --protocol http2 run --token "$TUNNEL_TOKEN"
fi
echo 'tunnel mode: ephemeral quick tunnel (URL below changes every restart).'
exec cloudflared tunnel --url ssh://localhost:22 --protocol http2
