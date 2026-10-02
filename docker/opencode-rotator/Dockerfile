FROM docker.io/nixos/nix:latest

# opencode-rotator: opencode CLI + alztrk/opencode-ip-rotator proxy + warp + cloudflared.
# Mirrors tests/vms/rotator.nix (rev fd8d86ff) + tests/vms/warp-rotator.nix (proxy-mode :40000).
# Second container alongside nix-builder on the same unprivileged box. No sshd:
# all access arrives via the Cloudflare tunnel to the proxy on :8000.
# Secrets (TUNNEL_TOKEN, ROTATOR_API_KEY) come from env at runtime — never baked.

ARG ROTATOR_REV="fd8d86ff06c5320fb11d28e86717154ba63603c5"

RUN nix-channel --add https://nixos.org/channels/nixos-25.05 nixpkgs \
  && nix-channel --update \
  && NIXPKGS_ALLOW_UNFREE=1 nix-env -iA \
    nixpkgs.python312 \
    nixpkgs.cloudflared \
    nixpkgs.cloudflare-warp \
    nixpkgs.curl \
    nixpkgs.gnused \
    nixpkgs.procps \
  && nix-collect-garbage -d \
  && mkdir -p /app/rotator /rotator-state /root/.config/opencode

# Upstream rotator source (server.py does `from rotator import ...` so all
# files must share one dir) + Python deps (websockets REQUIRED per 500-hunt fix).
RUN curl -fsSL "https://github.com/alztrk/opencode-ip-rotator/archive/${ROTATOR_REV}.tar.gz" \
      | tar -xz -C /tmp \
  && cp /tmp/opencode-ip-rotator-*/server.py /tmp/opencode-ip-rotator-*/rotator.py \
        /tmp/opencode-ip-rotator-*/rate_limits.py /app/rotator/ \
  && cp -r /tmp/opencode-ip-rotator-*/templates /app/rotator/ \
  && rm -rf /tmp/opencode-ip-rotator-* \
  && python3 -m ensurepip --upgrade \
  && pip3 install --no-cache-dir \
    fastapi "uvicorn[standard]" pydantic curl_cffi jinja2 prometheus-client websockets

# opencode CLI: prefer nixpkgs when present, else upstream install script.
RUN (nix-env -iA nixpkgs.opencode && echo "opencode: from nixpkgs") \
  || (curl -fsSL https://opencode.ai/install | bash && echo "opencode: from upstream install script")

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENV METRICS_DB_PATH=/rotator-state/metrics.db \
    PROXY_LIST_FILE=/rotator-state/proxies.txt \
    OPENCODE_ZEN_HOST=127.0.0.1 \
    OPENCODE_ZEN_PORT=8000 \
    OPENCODE_ZEN_TARGET_BASE=https://opencode.ai/zen/v1 \
    WARP_ROTATOR_URL=http://127.0.0.1:8001 \
    MAX_RETRIES_ON_429=3

# Reachability gate (any HTTP code counts; upstream /health always bodies 200).
HEALTHCHECK --interval=30s --timeout=15s --retries=3 \
  CMD curl -fs --max-time 10 http://127.0.0.1:8000/health || exit 1

VOLUME /rotator-state
EXPOSE 8000

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
