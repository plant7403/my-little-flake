# ip-rotator knowledge (pointer)

The only live source is the standalone flake `~/Projects/ip-rotator`:

- `src/proxy.js` — Bun proxy for opencode.ai free models, OpenAI-compatible on `:8000`.
- `src/rotator.js` — Nym exit rotator on loopback `:8001`.
- `nixos/*.nix` — the two systemd units exposed as `nixosModules`.
- `AGENTS.md` — measured facts, client-gate details and deploy chain; authoritative docs.
- `src/tests/`, `src/smoke.js` — unit tests and live check.

This flake consumes it as input `ip-rotator`
(`git+file:///home/inti/Projects/ip-rotator`) and imports
`inputs.ip-rotator.nixosModules.default` in `hosts/stellar/services/default.nix`.
The input is pinned by rev in `flake.lock`. No rotator or proxy source and no
NixOS modules for it remain in this repo. The old Python proxy, the separate
`~/Projects/opencode-ip-rotator` checkout, WARP rotation and the VM rotator
fleet are gone; their old evidence packs describe retired designs.

Known-good baseline (owner-reported 2026-11-20): 15-tool cap, `new_context`
strip, token-metered quota-wall handling, and random Nym exits. Do not regress
them; details are in the canonical `AGENTS.md`.

## What this host runs

- proxy: `0.0.0.0:8000`, no auth on any endpoint. `tailscale0` is a firewall
  trusted interface, so the tailnet reaches it; `8000` is absent from
  `allowedTCPPorts`, so the LAN cannot spend the free quota. The upstream
  loopback bind is overridden in `hosts/stellar/configuration.nix`.
- rotator control: `127.0.0.1:8001`, local only. It reconnects the Nym tunnel,
  which interrupts every connection on the host. The unit name
  `ip-warp-rotator` is historical and stays because tier modules override it
  by name.
- clients: omp `local-proxy`, opencode provider `ip-rotator`, quickask and
  dashy, all on `http://127.0.0.1:8000/v1`.

## The restart trap

A commit in `~/Projects/ip-rotator` ships nothing until
`nix flake update ip-rotator` and a rebuild. `systemctl restart` re-executes
the old store bytes. Before claiming anything about live behaviour, compare:

```bash
git -C ~/Projects/ip-rotator rev-parse HEAD
jq -r '.nodes["ip-rotator"].locked.rev' flake.lock
systemctl show ip-rotator-proxy.service -p ExecStart --value
```

`ip-rotator-proxy` is a **system** unit; `systemctl --user show` reports it
dead while it is running.

## Checks

```bash
bun test ~/Projects/ip-rotator/src/tests/    # no network
bun ~/Projects/ip-rotator/src/smoke.js       # live; spends free quota
```

`smoke.js` may trigger a rotation on a spent exit. Point `ROTATOR_URL` at a
dead port if that would be too disruptive.
