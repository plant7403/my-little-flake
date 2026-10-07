# ip-rotator knowledge (pointer)

The durable knowledge about the ip-rotator / ip-rotator-proxy work — failure modes, root causes,
gates, traps — lives with the code it describes:

- **Canonical:** `~/Projects/opencode-ip-rotator/docs/agent-lessons.md` (what broke, why, and the check that catches it)
- **Runbook:** `~/Projects/opencode-ip-rotator/docs/operations.md` (health, catalogue, shipping a change, gates)
- **Repo rules:** `~/Projects/opencode-ip-rotator/AGENTS.md`

This file repeats only what an agent working *inside this flake* needs on the spot. It is a
pointer, not a copy: if the two ever disagree, the two files above win.

## What this host runs

`hosts/stellar/services/ip-rotator-proxy.nix` + `ip-warp-rotator.nix`, from the vendored fork
snapshot at `hosts/stellar/services/ip-rotator-src`.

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

## The restart trap (costs hours if forgotten)

`src = ./ip-rotator-src` + `ExecStart` interpolation means the unit is pinned to the immutable
store path of the last build. `systemctl restart` re-executes the **old bytes**; only a rebuild
ships source.

```bash
systemctl show ip-rotator-proxy.service -p ExecStart --value      # what is actually running
nix eval --raw ~/my-little-flake#nixosConfigurations.stellar.config.systemd.services.ip-rotator-proxy.serviceConfig.ExecStart
```

These two must agree before any claim about live behaviour. Measured 2026-10-07: they did **not**.
Direction was established by diffing the files, not by guessing from the store paths:

```bash
LIVE=$(systemctl show ip-rotator-proxy.service -p ExecStart --value | tr ' ' '\n' | grep server.py)
diff -u "$LIVE" hosts/stellar/services/ip-rotator-src/server.py | head -40
diff -u "$LIVE" hosts/stellar/services/ip-rotator-src/zen_session.py | wc -l   # 0 = identical
```

Result: the tree is **newer** — it carries a flow-lease redesign (`MAX_FLOW_LEASES`, `flow_key`
lease column, rewritten `acquire_flow_lease`) the live build lacks; `zen_session.py` is identical.

Those tree changes were **uncommitted** at that moment — a concurrent lane was mid-edit. So:

```bash
git status --porcelain -- hosts/stellar/services/ip-rotator-src   # before rebuilding, not after
```

`M server.py` / `M rotator.py` there means a rebuild would ship another lane's unfinished work.

Other flake-side traps:

- `ip-rotator-proxy` is a **system** unit; `systemctl --user show` reports it dead while it lives.
- `python env` must include `websockets` (journal noise / 500 hunt) and `requests` (without it
  `import zen_session` at module scope kills the whole service, not just the fallback).
- `MAX_RETRIES_ON_429=3` is deliberate: the default 8-attempt loop outlasts every client timeout.
- SIGTERM is ignored for the full 90 s `TimeoutStopUSec` then SIGKILL — a **shutdown** hang. Requests
  in flight during a rebuild die rather than drain; do not debug it as a boot fault.
- Never `pkill -f ip-rotator-src/server.py`: it matches the live nix-store build too.
- Quota verdicts need the 429 + header + body triple; a status code alone is not a verdict.

## Evidence packs

Historical evidence lives in `.omo/evidence/`: `dual-rotator-watchdog`, `rotator-rootcause`,
`rotator-agent-loop`, `cluster-rotator`, `ip-rotator-review-2026-10-03`. The VM-based rotator fleet
they describe was **retired** 2026-09-29 — nothing runs, so do not go looking for a live VM.

## Known open item

`~/Projects/opencode-ip-rotator` and `hosts/stellar/services/ip-rotator-src` have diverged code
(the Projects tree has `zen_session.py` absent upstream; the vendored copy carries the SSE
verbatim-replay backport and the per-model probe-verdict fixes). Reconciling them is unresolved.
