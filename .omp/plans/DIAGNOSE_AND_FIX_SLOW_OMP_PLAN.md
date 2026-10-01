# Diagnose and fix slow `omp` startup (multi-minute stall at `createAgentSession`)

## Context

Observed symptom, verbatim from the user-facing startup notice:

```
Still starting after 92s — phase: capability:hooks:omp-plugins
  logs: /home/egkuznet/.omp/logs/omp.2026-10-01.1580401.log · re-run with PI_DEBUG_STARTUP=1 for streaming phase markers
Still starting after 105s — phase: createAgentSession
```

Startup crosses the `capability:hooks:omp-plugins` phase boundary within 92 s, then
spends at least another 105 s (and possibly unbounded time, since the notice stops
being emitted once the timeout ladder is exhausted) inside `createAgentSession`. The
end state wanted: `omp` reaches an interactive prompt in a few seconds, with the
notice either never appearing or appearing with accurate phase attribution, and the
stalling component identified and fixed (or documented) rather than guessed at.

Scope is the `omp` process on host `cluster` (this machine). Config lives in
`~/.omp/agent/`; no root, no package installs; edits are to user-scoped files only.

### Already established (do not redo)

- Log directory `~/.omp/logs/` holds one file per run, named `omp.<YYYY-MM-DD>.<pid>.log`.
  The run in question is `~/.omp/logs/omp.2026-10-01.1580401.log` (35 lines at inspection time).
- The host is Ubuntu with a 4.7 GB `$HOME` partition; `~/.omp/agent` holds several
  SQLite databases (`agent.db`, `history.db`, `models.db` 6.9 MB, `skill-descriptions.db`,
  `composer.db`) with large `-wal` files and a `models.db-wal` of ~4.4 MB observed.
- `~/.omp/agent` already contains four extension entry points that run at
  extension/hook load time: `extensions/pi-rtk-optimizer/`,
  `extensions/herdr-omp-agent-state.ts`, `extensions/pi-permission-system/`,
  `extensions/desktop-notify.ts`.
- `~/.omp/agent/mcp.json` exists and was recently edited (mtime ~6 h ago, with a
  `.bak-2026-10-01` sibling), so MCP server spawning is a live candidate.
- ~40 managed skills in `~/.omp/agent/managed-skills/` plus user skills in
  `~/.omp/agent/skills/`; skill description scanning is a known cost (`skill-descriptions.db`).
- A prior session recorded that Mnemopi can leave its backend un-initialised and emit
  `not initialised` on `xd://recall`; its startup initialisation is a lock-contention
  candidate (see the `mnemopi-backend-inert-lock-contention` and
  `omp-freeze-io-stall-diagnosis` skills for the measured signatures).
- Do NOT modify tests or verification assets to make any check pass. Do NOT install
  packages, edit `/etc`, or attempt `sudo`.

## Approach

Diagnosis is measurement-first: every step below either produces a timing fact that
narrows the next step, or removes one candidate. Candidates are eliminated strictly in
the order given, and each elimination is proven by a *timed* run, never by assumption.

### Step 1 — Extract the existing timeline from the stalled run's log (read-only)

Read `~/.omp/logs/omp.2026-10-01.1580401.log` in full (35 lines; read the whole file,
not a range). For every line record the embedded timestamp, the phase label, and the
component name. Produce a plain gap table: for each consecutive pair of timestamped
lines, the elapsed wall time and the phase it ended in. Identify the single longest
gap and the component active across it.

- If the log already attributes the long gap to a named component (e.g. a specific
  extension, an MCP server name, a memory/embedding backend), skip Steps 2–3 and go
  straight to Step 4 with that component.
- If the log carries no per-phase timestamps (plausible: 35 lines for a 105 s run
  means coarse or missing stamps), say so and continue to Step 2 — do not treat the
  absence as a fault to fix.
- If the log is truncated at process death and simply stops mid-phase, record the last
  component line seen and continue; that is still a usable hint, not proof.

### Step 2 — Re-run with streaming phase markers and capture per-phase durations

Run, from `/home/egkuznet` (not the flake repo; no repo state is touched):

```bash
cd /home/egkuznet
PI_DEBUG_STARTUP=1 omp 2>&1 | tee /tmp/omp-startup-baseline.log
```

The log line above must go to `/tmp`, never to `~/.omp` or the working tree. Time the
run with `time` if the marker stream is too coarse, and kill the interactive session
with Ctrl-C once the prompt is reached — the run must terminate, not hang. Record:
wall time to prompt, and the ordered list of phase markers with their timestamps.

The marker stream is the authoritative phase breakdown for every later branch below.
If `PI_DEBUG_STARTUP=1` produces no additional markers on this build
(`unverified — confirm first`: the flag's effect is stated by omp's own notice text,
not yet observed here), fall back to comparing this run's total wall time against the
`time` output, and use the bisection in Step 3 as the sole discriminator.

### Step 3 — Bisect the candidate components, in this fixed order

Each step below is one timed run with exactly one thing disabled, compared against the
Step 2 baseline. Record wall time to prompt for each. Stop bisecting as soon as one run
returns to a few seconds — that component is the culprit and Step 4 is scoped to it.

3a. **Extensions.** `omp` accepts per-run extension selection via the tools/extension
flags; the exact flag spelling on this build is `unverified — confirm first` — run
`omp --help` and use the flag that disables loading of `~/.omp/agent/extensions/*`
(commonly `-e none`, `--no-extensions`, or an empty `--tools` set). If no such flag
exists on this build, the equivalent is a *temporary* move of the four entries out of
`~/.omp/agent/extensions/` to `/tmp/omp-ext-backup/` and back immediately after the
timed run — reversible, user-scoped, and restored in the same step; never leave the
backup in place, and never delete the originals.

3b. **MCP servers.** Neutralise `~/.omp/agent/mcp.json` for one run only by pointing
the run at an empty file: if omp reads `OMP_MCP_CONFIG` (or an equivalent
config-path env var) — `unverified — confirm first`, confirm via `omp --help` or the
`verify-omp-slash-commands` skill — use it with `/tmp/empty-mcp.json` (contents: `{}`).
Otherwise copy `mcp.json` to `/tmp/mcp.json.bak-<epoch>`, write an empty `{}` in its
place, run, then restore from the backup in the same step and verify with
`cmp` that the restore is byte-identical.

3c. **Memory/embedding backend (Mnemopi).** If Mnemopi is active in
`~/.omp/agent/config.yml` (grep it — the config was edited 6 h ago), disable its
embedding/recall provider for one run using the config's own on/off key rather than by
deleting state. This is the candidate covered by the
`mnemopi-backend-inert-lock-contention` skill: read that skill first and follow its
measured disable path, because the known failure is a *lock* that serialises start, not
a missing binary. The state directory is `~/.omp/agent/memories/mnemopi/`.

3d. **Skill scanning.** Skills are enumerated from `~/.omp/agent/managed-skills/` and
`~/.omp/agent/skills/`. Time a run with the skill directories temporarily relocated to
`/tmp` (same reversible move discipline as 3a) only if 3a–3c all came back slow; the
`vendor-nested-third-party-skills` skill records that this scan is filesystem-bound and
that a nested layout can multiply it.

3e. **I/O saturation.** If every bisect run stays slow, the stall is outside the
loadable-component set. Take the IO-stall path from the `omp-freeze-io-stall-diagnosis`
skill: sample `iostat`/`vmstat` and `df -h ~` during a startup, and check for a full
4.7 GB `$HOME` (a full home previously corrupted SQLite state on this host) and for
`~/.omp/agent/*.db-wal` growth that indicates a checkpoint stall.

### Step 4 — Fix the identified component

Exactly one of these, decided by Step 3's result:

- **Extension-owned (3a).** The named extension is the cost. Within that extension's
  own directory, remove the expensive work from the startup/hook path rather than
  disabling the extension wholesale: move the offending initialisation (network
  probe, subprocess spawn, large file scan, blocking `await` at module top level) out
  of top-level module evaluation and behind the first hook that needs it, or gate it
  behind an env check that defaults to off. Keep the extension's user-visible feature
  intact; if the feature is only useful interactively, initialise it lazily on the
  first relevant event instead of at load. Delete the code the change makes dead.
- **MCP-owned (3b).** Slow servers are started eagerly. Change
  `~/.omp/agent/mcp.json` so that any server whose start is slow is either removed or
  its connection made lazy/on-demand — `unverified — confirm first`: this file's
  supported schema for deferred startup; confirm against `omp --help`, the
  `verify-omp-slash-commands` skill, or omp's bundled docs at `omp://` before editing.
  Do not invent keys. If no lazy-start schema exists, remove the server and record the
  capability the user loses.
- **Mnemopi-owned (3c).** Follow the disable/stagger path from the
  `mnemopi-backend-inert-lock-contention` skill in
  `~/.omp/agent/config.yml` (no state deletion). If the only workable fix is "keep
  embeddings off", that is a real, accepted end state: the config change plus a note
  in `~/thoughts/research/` recording why.
- **I/O-owned (3e).** Free space in `$HOME` per the `stellar-home-disk-reclaim` /
  `cluster` guidance (prune `~/.omp/logs/*` older runs, `~/.omp/agent/*.db-wal`
  checkpoints via a normal `omp` maintenance path — not raw file deletion of live
  databases) and re-time.

Every config change goes through `write` to `cfg://…` for the live session and
`cfg://…/save` to persist, per the `omp-settings-live-edit` / `verify-omp-config-changes`
workflows; after any persisted change, verify the live session actually picked it up.

### Step 5 — Confirm the fix in a clean run

Fresh run, same working directory as the Step 2 baseline, no ad-hoc env flags other
than the one permanently intended:

```bash
cd /home/egkuznet
time omp
```

Compare to the Step 2 baseline. Also re-run the exact command from the Context
verbatim and confirm the `Still starting after 92s` / `105s` notice no longer appears.

## Critical files & anchors

- `~/.omp/logs/omp.2026-10-01.1580401.log` — the only primary evidence for the stall;
  its longest timestamp gap names the culprit. 35 lines; read it whole.
- `~/.omp/agent/config.yml` — recently edited (6 h ago); holds the Mnemopi/embedding
  and any lazy-start toggles. Edit via `cfg://`, never as a raw file write.
- `~/.omp/agent/extensions/{pi-rtk-optimizer,herdr-omp-agent-state.ts,pi-permission-system,desktop-notify.ts}`
  — the four load-time extension entry points; the prime suspect for work performed
  before the first prompt.
- `~/.omp/agent/mcp.json` — recently changed, with `.bak-2026-10-01` beside it; the
  eager-spawn candidate.
- `~/.omp/agent/*.db` + `-wal` — SQLite state on a 4.7 GB home; the I/O candidate.

## Verification

1. **Phase attribution (Step 1/2).** From the Step 2 marker stream, produce a
   phase-ordered list where the sum of gaps equals total startup. Expected: one phase
   accounts for ≥80 % of the total, and its name is recorded verbatim.
2. **Bisect proof (Step 3).** At least one timed run with a single component disabled
   returns to a few seconds. Expected: `time omp` real time drops by ≥80 % versus the
   Step 2 baseline, with everything else identical. If no run drops the time, that fact
   is the finding — go to 3e and report the I/O evidence instead of claiming a fix.
3. **Post-fix behaviour (Step 5).** Concrete input: a cold `time omp` from
   `/home/egkuznet`. Expected observable output: prompt reached in single-digit
   seconds, and the `Still starting after 9Ns` notice is absent from stderr across two
   consecutive runs.
4. **No collateral breakage.** After any config/extension edit, the changed surface is
   exercised, not just re-launched: if an extension was changed, the hook that was
   modified must be observed firing in a normal interactive turn (its log line or
   visible effect), proving the feature still works and was not merely skipped.
5. **Restoration audit.** `ls ~/.omp/agent/extensions ~/.omp/agent/mcp.json` plus
   `cmp ~/.omp/agent/mcp.json /tmp/mcp.json.bak-<epoch>` for any temporary
   neutralisation: expected byte-identical restore of every file that was only moved
   for measurement. No leftover backups outside `/tmp`.

## Assumptions & contingencies

- Assumption: the stall is reproducible on this host. If Step 2's baseline run is fast
  (< 10 s) with no notice, the original stall was transient — then re-run three times
  and report frequency; only if it recurs in ≥1 of 3 does the bisection in Step 3
  proceed, and otherwise the deliverable is the evidence table from Step 1, not a fix.
- Assumption: `~/.omp/logs/` is writable and the stalled run's log survives. If the
  named log is gone or empty, use the most recent non-empty log from the same day and
  reproduce with `PI_DEBUG_STARTUP=1` instead.
- Contingency: if `omp --help` exposes no flag for disabling extensions or MCP
  config, use the temporary-relocation method described in 3a/3b, restore immediately,
  and record that the bisection was done by relocation rather than by flag.
- Contingency: if the fix requires a capability the user relies on (an MCP server, an
  extension feature), prefer the lazy/deferred form over removal; if no deferred form
  exists, stop and report the choice needed rather than silently deleting the feature.
- Contingency: if `$HOME` is at its limit, do the Step 3e space reclamation *before* any
  measurement, since measurement noise from a full filesystem would invalidate timings.
