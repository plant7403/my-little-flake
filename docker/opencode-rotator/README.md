# opencode-rotator (builder box, second container)

Runs upstream `alztrk/opencode-ip-rotator` (`fd8d86ff`) as proxy `:8000` +
control `:8001` (loopback-only), plus the opencode CLI, `cloudflared`, and
best-effort WARP proxy-mode (`:40000`). Mirrors `tests/vms/rotator.nix` +
`tests/vms/warp-rotator.nix`. Lives next to `nix-builder`, never replaces it.

## State

`$SSD/opencode-rotator-state/` → `/rotator-state` (`metrics.db`,
`proxies.txt`, warp registration). Survives container recreates.

## Keys (never baked)

`opencode-rotator.env` (0600) in the state dir:

```sh
TUNNEL_TOKEN=<named-tunnel-token>  # empty/missing → ephemeral quick tunnel
```

Upstream exposes no auth on any endpoint (`/api/rotate`, `/metrics`,
control `:8001` are all open by design). Protection is purely
topological: the proxy binds `127.0.0.1:8000`, control `:8001` is never
published and never tunneled — the tunnel forwards to `:8000` only.

## Deploy (on the builder box)

```sh
bash bootstrap-opencode-rotator.sh
```

Replace `IMAGE=ttl.sh/opencode-rotator-XXXX:48h` with the real pushed tag
after `docker build -t <tag> docker/opencode-rotator && docker push <tag>`.

## Verify

```sh
docker logs opencode-rotator          # want: proxy :8000 reachable
docker exec opencode-rotator curl -s http://127.0.0.1:8000/metrics | head
curl https://<hostname>/v1/models    # from stellar via tunnel
```

Control `:8001` is never tunneled (loopback-only by design).

## Upgrade

Re-run the bootstrap (pulls, recreates, keeps state). `nix-builder` is
untouched (separate name, image, state dir, tunnel token).
