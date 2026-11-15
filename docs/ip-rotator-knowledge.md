# ip-rotator knowledge (pointer)

The standalone flake at `~/Projects/ip-rotator` is the **only live and canonical source**:
`src/` (session-backed relay via `zen_session.py`, ~4k-line
`server.py`). `~/Projects/opencode-ip-rotator` is archived reference only — it lacks
`zen_session.py` and its `docs/RECOVERY-PLAN.md` defect register (2026-09-30) describes the
pre-session direct-relay design; use it for methodology, not as a current defect list.
This flake consumes it as input `ip-rotator` (`git+file:///home/inti/Projects/ip-rotator` while the remote is down), pinned by rev in `flake.lock`.

- **Live audit tool:** `~/Projects/ip-rotator/src/diagnose.py` (scoreboard; exit 0 = no FAIL).
- **Quota wall:** the Zen free tier is an *account/anonymous-install* quota, not a proxy fault. When
  it is spent, every `opencode/*-free` turn through `opencode serve` completes with `parts=[]`, no
  `info.error`; the only evidence is `GET 127.0.0.1:3000/session/status`
  (`type:"retry"`, `action.reason:"free_tier_limit"`, `next:<epoch ms>`). Direct POST answers 403
  `FreeTierError`. Nothing in this repo can clear it; the proxy must report it, not mask it.
- **Repo rules:** `AGENTS.md` (this repo).

This file is a pointer to the live canonical source. The actual durable knowledge lives in the
files above and the live audit tool.

## What this host runs

Units come from the `ip-rotator` flake (`nixos/ip-rotator-proxy.nix` + `nixos/ip-warp-rotator.nix`, via `inputs.ip-rotator.nixosModules.default` imported in `hosts/stellar/services/default.nix`).

- proxy: `0.0.0.0:8000` — **no auth on any endpoint**, so the bind *is* the access control.
  Reachable on LAN and tailnet ⇒ spendable Zen quota over the rotating WARP identity.
  Re-close: loopback bind + drop `8000` from `allowedTCPPorts` in `hosts/stellar/configuration.nix`.
- rotator control: `:8001`, `rotator.py` hardcodes `0.0.0.0`. No firewall rule → LAN-blocked but
  tailnet-reachable. Leave it that way.
- rotation: every 300 s, on the **host** WARP identity — all stellar egress changes IP every
  5 minutes. Accepted (bd `my-little-flake-1u2p`).
- session fallback needs a local `opencode serve` on `127.0.0.1:3000`
  (`SESSION_UPSTREAM_ENABLED=1`); the Zen free-tier refusal is a verdict on the HTTP **route**, not
  on the model id.

## Health surface (schema v2)

Both endpoints answer from observed dependencies, not lifetime counters. The proxy's
`GET /health` (and the rotator's `GET :8001/health`, shared with `/status`) publish:

- `status`: `healthy` / `degraded` / `unhealthy`.
- `checks`: one named verdict per requirement (`PASS`/`WARN`/`FAIL`/`SKIP`) with the
  evidence behind it. Proxy checks: `rotator`, `warp`, `nym`, `session`, `direct`,
  `responses`, `models`, `database`. Rotator checks: `warp_cli`, `warp_tunnel`,
  `warp_egress`, `nym_tunnel`, `rotation`, `health_probe`.
- `dependencies`: the raw observations (`warp.connected/state/network/exit_ip`,
  `nym.connected/exit`, session counts and quota wall, `direct.skipped`, …).
- `recent_responses`: the last 20 real API responses with status, route and latency;
  `last_upstream`: the last direct and session upstream observation.
- `health_version: 2`. The proxy returns HTTP 200 for every verdict (callers use `curl -fs`
  and would restart-loop on non-200); read `status`, not the status code.

Semantics worth remembering: a disconnected WARP with Nym still connected is
`degraded` (the host has egress, the rotator cannot move it); both tunnels down plus a
failed session path is `unhealthy`; a quota wall is reported as `degraded`/`unhealthy`
by coverage, never disguised. `GET /health?deep=true` bypasses the WARP/Nym/egress and
session caches when an operator needs a live answer. The external `builder-health-check`
unit treats `healthy` and `degraded` as reachable; only `unhealthy` fails it, while the
`proxy_dependency_health` gauge carries the per-check detail for alerting.

`diagnose.py` consumes the same checks (`health-schema`, `warp-health`, `vpn-health`,
`session-health`, `egress-health`, `rotator-checks`, `recent-responses`,
`last-upstream`) and fails if an old schema is deployed or if `status=healthy`
contradicts a FAIL/WARN check.

## The restart trap (costs hours if forgotten)

`src = ../src` (inside the ip-rotator flake) + `ExecStart` interpolation means the unit is pinned to the immutable
store path of the last build, and the flake input is pinned by rev in `flake.lock`: a commit in `~/Projects/ip-rotator` ships nothing until `nix flake update ip-rotator` + a rebuild. `systemctl restart` re-executes the **old bytes**; only a rebuild
ships source.

```bash
systemctl show ip-rotator-proxy.service -p ExecStart --value      # what is actually running
nix eval --raw ~/my-little-flake#nixosConfigurations.stellar.config.systemd.services.ip-rotator-proxy.serviceConfig.ExecStart
```

These two must agree before any claim about live behaviour. Measured 2026-10-07: they did **not**.
Direction was established by diffing the files, not by guessing from the store paths:

```bash
LIVE=$(systemctl show ip-rotator-proxy.service -p ExecStart --value | tr ' ' '\n' | grep server.py)
diff -u "$LIVE" ~/Projects/ip-rotator/src/server.py | head -40
diff -u "$LIVE" ~/Projects/ip-rotator/src/zen_session.py | wc -l   # 0 = identical
```

Result: the tree is **newer** — it carries a flow-lease redesign (`MAX_FLOW_LEASES`, `flow_key`
lease column, rewritten `acquire_flow_lease`) the live build lacks; `zen_session.py` is identical.

A rebuild ships the rev locked in `flake.lock`, never the ip-rotator worktree. Before rebuilding:

```bash
git -C ~/Projects/ip-rotator rev-parse HEAD
jq -r '.nodes["ip-rotator"].locked.rev' ~/my-little-flake/flake.lock   # must match
git -C ~/Projects/ip-rotator status --porcelain   # M = uncommitted work, NOT shipped
```

Other flake-side traps:

- `ip-rotator-proxy` is a **system** unit; `systemctl --user show` reports it dead while it lives.
- `python env` must include `websockets` (journal noise / 500 hunt) and `requests` (without it
  `import zen_session` at module scope kills the whole service, not just the fallback).
- `MAX_RETRIES_ON_429=3` is deliberate: the default 8-attempt loop outlasts every client timeout.
- SIGTERM is ignored for the full 90 s `TimeoutStopUSec` then SIGKILL — a **shutdown** hang. Requests
  in flight during a rebuild die rather than drain; do not debug it as a boot fault.
- Never `pkill -f server.py`: it matches the live nix-store build too; kill by PID.
- Quota verdicts need the 429 + header + body triple; a status code alone is not a verdict.

## Evidence packs

Historical evidence lives in `.omo/evidence/`: `dual-rotator-watchdog`, `rotator-rootcause`,
`rotator-agent-loop`, `cluster-rotator`, `ip-rotator-review-2026-10-03`. The VM-based rotator fleet
they describe was **retired** 2026-09-29 — nothing runs, so do not go looking for a live VM.

## Known open item

`~/Projects/opencode-ip-rotator` (the old standalone checkout) is not on disk as of 2026-11-15; `~/Projects/ip-rotator` is the only tree.
