# beads-dashboard diagnosis 2026-09-20 (e0x2 + 3p8, read-only)

## TL;DR

Both open beads are explained by **one residual server-side defect** in the
already-patched `beads-dashboard`, plus a poll/cache interaction that turns it
into a permanent load generator:

- Live `bd export --all` (221 records, bd 1.0.3) emits **all** records with
  `"priority": <int>`, `"type": null`, **`"depends_on": null`**.
- The compat patch (`8dd69028`) normalizes `priority`/`type` but uses
  `b.setdefault("depends_on", [])`, which is a no-op when the key exists with
  value `None`. The very next lines then crash 100% of the time:
  `dep_dst not in None` (swallowed, edges silently dropped) and
  `for d in None` → `TypeError` → `/api/beads` **HTTP 500 on every request**.
- Because `_load_beads` only populates its 20s TTL cache on success, the cache
  **never fills**: every frontend poll (10s/30s, `setInterval(Q,a?3e4:1e4)`)
  re-runs `bd export --all` (timeout 30) + `bd dep list <221 ids>` (timeout 30)
  sequentially — up to 60s+ wall per poll — and still gets a 500.
- `ThreadingHTTPServer` + TTL cache (`78b5bd4e`) are deployed in the installed
  build, so the server no longer hard-wedges; instead polls pile up
  concurrently against Dolt under host load ~33, contending with the pre-commit
  hook's own `bd export` ("Exported 221 issues"), and the backlog grows.
- 3p8 "UI then black": page skeleton renders, first poll returns 500 for
  `/api/beads` (guarded client-side by `Array.isArray`, state stays empty) and
  `Error: ...` text for `/api/mermaid`, which is fed to `mermaid.render()`
  (`Zt.render(A,e)`) — a mermaid parse throw during render blanks the page.
  (Original int-priority `PriorityBadge.toLowerCase` crash is fixed; the black
  screen now comes from the 500 path above.)

No code fix applied in this lane: any fix needs a rebuild + service restart to
verify, which is out of scope (owner-gated). Concrete one-line proposal below.

## Source locations

- Derivation: `pkgs/beads-dashboard/default.nix` (pname 0.2.0, upstream
  `ntellis/beads-dashboard@main`, patches `bd-compat.patch`, `bd-perf.patch`).
- Wired into user env: `home-manager/programs.nix:117`.
- Installed build verified to contain both patches:
  `/nix/store/3pwpx27zxv0yjpg0d75i9y1158ckcbm8-beads-dashboard-0.2.0/.../server.py`
  (`_PRIO_MAP` L213, `_BEADS_CACHE_TTL = 20.0` L252,
  `ThreadingHTTPServer` L831). No dashboard process was running at diagnosis
  time (`ps` clean); binary at `/etc/profiles/per-user/inti/bin/beads-dashboard`.
- Patch history (both on `dev`): `8dd69028` (compat, 2026-09-16),
  `78b5bd4e` (perf, 2026-09-19).

## e0x2: 60s+ dep-list per poll — root cause

1. `_load_beads_uncached` (server.py L~274-310) runs **sequentially**:
   `bd export --all` (timeout=30) then `bd dep list <all-221-ids> --json`
   (timeout=30). Worst-case wall per cache miss: **60s+** — matches the issue
   title exactly.
2. `bd dep list` has no `--all` flag (`bd dep list --help` checked); batching
   all 221 ids into one argv is the only whole-graph path, i.e. 221 sub-queries
   per poll against Dolt, each poll spawning 2 fresh `bd` processes.
3. Cache never fills (see 500-always below), so the 20s TTL is decorative:
   at the 10s poll branch **every poll** pays the full export+dep-list price.
   ThreadingHTTPServer (perf patch) stops the single-thread wedge but lets
   slow polls overlap → N concurrent Dolt readers + the pre-commit hook's
   `bd hooks run pre-commit` export (BEADS_HOOK_TIMEOUT 300s,
   `.git/hooks/pre-commit`) → lock contention → each poll slower → backlog grows.
4. Frontend polls two endpoints per cycle: `fetch("/api/beads")` and
   `fetch("/api/mermaid")` — both funnel into `_load_beads`.

## 3p8: UI-then-black — root cause (two layers)

- **Layer 1 (fixed):** unpatched frontend `PriorityBadge`
  (`function gu({priority:e}){if(!e)return null;const t=e.toLowerCase();...}`)
  throws on truthy int priorities 1–4. (P0 `0` is falsy → accidentally safe.)
  Fixed server-side by `_norm_priority` in `bd-compat.patch`.
- **Layer 2 (STILL OPEN, proven live):** `_norm_bead` does
  `b.setdefault("depends_on", [])`, but live export carries the key with
  `None`. Verified 2026-09-20: **221/221 records** have `depends_on: None`
  (also `type` falsy 221/221, `priority` int 221/221). Consequences in
  installed `server.py`:
  - L~300 `if dep_dst not in by_id[dep_src]["depends_on"]` → `TypeError`
    (swallowed by `except: pass`; graph edges silently empty);
  - L~306 `edges = [(b["id"], d) for b in beads for d in
    b.get("depends_on", []) ...]` → **`TypeError: 'NoneType' object is not
    iterable`** (reproduced standalone against live record shape) → propagates
    out of `_load_beads` (outside the try) → `_handle_get_beads` returns 500.
  - So `/api/beads` 500s on **every** request; `/api/mermaid` returns
    `Error: ...` text with 500, which the client feeds to `mermaid.render()`.
  - Client fetch is `Promise.all([fetch("/api/beads"),fetch("/api/mermaid")])`
    with `Array.isArray(G)&&t(G)` guard on beads (stays empty) — the mermaid
    error-text → render throw is the black-screen vector. (Exact catch-block
    behavior in the minified bundle not fully traced; needs a live run.)
- Corroboration: e0x2's own description (filed Sep-16 22:32, **after** the
  compat patch landed ~17:00) still says "Backlog grows, UI not connected".

## Fix proposal (option b — needs owner rebuild/restart to verify)

One-line fix in `pkgs/beads-dashboard/bd-compat.patch`, `_norm_bead`:

```diff
-    b.setdefault("depends_on", [])
+    if not isinstance(b.get("depends_on"), list):
+        b["depends_on"] = []
```

Optional hardening (same patch, small): in `_load_beads`, cache the last-good
payload and serve it stale on exception instead of 500 (keeps UI connected
during Dolt contention). Poll-interval bump (10s→60s) is a product call, not
proposed blindly.

Verify path (owner lane): `nix-instantiate --parse` the touched `.nix`
(parse-only, no build), rebuild via agent, restart dashboard, `curl
localhost:<port>/api/beads | head -c 300` must be a JSON array, UI stays up
past 2 poll cycles.

## Live-verification outputs collected (read-only, bounded)

- `bd --version` → `bd version 1.0.3 (dev)`.
- `bd export --all` first record: `priority: 0` (int), `type: None`,
  `depends_on: None`.
- Full-export census: `records: 221, depends_on-is-None: 221,
  type-falsy: 221, priority-is-int: 221`.
- Standalone repro of installed logic with live shape:
  `REPRODUCED TypeError: 'NoneType' object is not iterable`.
- No dashboard process running; no logs dumped (bounded tails only per load
  discipline); no secrets touched; no `bd` writes issued.

## Suggested bd comments (DO NOT POST — for owner/agent to use)

- For `my-little-flake-3p8`:
  `Diagnosis 2026-09-20 (.omo/evidence/10h-run/beads-dashboard-2026-09-20.md):
  compat patch fixed the int-priority crash, but live export emits
  "depends_on": null on all 221 records and _norm_bead's setdefault does not
  clear it → TypeError → /api/beads 500 on every request → UI never connects
  (mermaid error-text → render throw → black). Proposed one-line fix in
  pkgs/beads-dashboard/bd-compat.patch (_norm_bead: coerce non-list
  depends_on to []); needs rebuild+restart to verify. Staying in_progress.`
- For `my-little-flake-e0x2`:
  `Same root defect as 3p8 (see evidence above): the 500-always path means the
  20s TTL cache never fills, so every 10s poll re-runs export(30s)+dep-list-221-ids(30s)
  = up to 60s+ wall per poll; ThreadingHTTPServer keeps it from wedging but
  polls pile up against Dolt + hook exports under load. Fix the depends_on
  crash first, then re-measure; consider last-good-stale-serve + poll-interval
  review only after. Staying in_progress.`

Beads state: both issues left `in_progress`, untouched by this lane.
