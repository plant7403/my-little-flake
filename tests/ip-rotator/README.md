# ip-rotator hermetic checks

Runs the REAL production fork (`hosts/stellar/services/ip-rotator-src`) against a
scriptable fake upstream, inside a NixOS VM. No live Zen, no WARP, no
free-tier quota, no secrets.

## Why this exists

Two things were wrong with the testing before this:

- **Fidelity.** `tests/vms/rotator.nix` and `tests/vms/warp-rotator.nix` both
  fetch **upstream** `alztrk/opencode-ip-rotator` (rev `fd8d86ff`), and
  `warp-rotator.nix` plants upstream's `server.py` into the state dir.
  Production deploys the fork. The old VM suite therefore validated a different
  codebase than the one that runs.
- **Hermeticity.** The pytest suite ran on the host against live Zen and live
  WARP: it burned quota, depended on `warp-cli` being Connected, and could not
  deterministically produce the failures that actually happen (403 FreeTierError,
  410 retirement, 429 quota, 5xx amplification, a dead shared link).

## Running it

```sh
nix build .#checks.x86_64-linux.ip-rotator      # ~2 min after first build
nix flake check                                 # includes it
```

For fast iteration without booting a VM, the same driver runs on the host
inside the service's own dependency set:

```sh
nix-shell -p "python3.withPackages (p: [ p.fastapi p.uvicorn p.pydantic \
  p.curl-cffi p.jinja2 p.prometheus-client p.websockets p.requests ])" \
  --run "python3 tests/ip-rotator/run_checks.py tests/ip-rotator/scenarios/classification.json"
```

## How it works

`fake_upstream.py` plays **both** upstreams from one port, so the proxy sees the
production topology:

| path | role |
|---|---|
| `/zen/v1/models`, `/zen/v1/chat/completions` | the Zen catalog + generation |
| `/provider` | opencode's provider registry (`connected` is load-bearing) |
| `/session`, `/session/{id}/message` | the opencode session backend |

The proxy is pointed at it purely through env vars it already reads — no proxy
code is patched:

    OPENCODE_ZEN_TARGET_BASE=http://127.0.0.1:<fake>/zen/v1
    OPENCODE_SESSION_BASE=http://127.0.0.1:<fake>

Each scenario is a JSON table mapping model id to an outcome. A behaviour
unlisted in the table resolves to **unknown**, never to "ok" — otherwise an id
nobody scripted would come back 200 and get advertised.

## Scenarios

- `classification.json` — one row per upstream status the proxy must tell
  apart: 200, 403 FreeTierError, 410 Gone, 429 quota, 5xx, an id **absent from
  the Zen catalog but still in the local registry** (the retirement case seen
  2026-10-17), and an id no registry mentions.
- `link_down.json` — the shared-link outage. Phase 1 proves the models work;
  phase 2 kills the link mid-run and asserts **nothing is recorded as a model
  refusal**. This is the regression guard for the incident where a rebuild
  SIGTERMed the rotator, its cleanup disconnected WARP, and every model 503'd —
  which reads exactly like N dead models and cost an hour of editing model lists
  that were fine.

## Adding a case

Add a row to a scenario's `catalog` / `session_models` and an `expect` entry.
`run_checks.py` prints every verdict side by side and reports all failures
rather than stopping at the first, so one run shows the whole classification.

## Gotcha for maintainers

The fake's assistant reply must carry `info.finish` (terminal) **and**
`info.modelID` (matching the request). `zen_session` applies the agent loop's
own exit condition and re-checks which model answered; omit either and every
scripted-good model grades as `session:unanswered` /
`session:reply_model_unverifiable`, which makes the harness lie about a healthy
proxy. This cost two debug rounds to find and is why the field is commented at
the point of use in `fake_upstream.py`.
