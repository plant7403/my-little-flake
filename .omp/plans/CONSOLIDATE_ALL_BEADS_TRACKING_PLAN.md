# Consolidate all Beads tracking into `my-little-flake`

## Context

You have two independent `bd` (beads) databases that drifted apart, and three
instruction files that describe them incorrectly.

**The broken state.** `~/my-little-flake/.beads` has a `metadata.json` declaring an
embedded Dolt backend, but the `embeddeddolt/` directory is gone — every `bd` command
there fails with `Error: no beads database found`. The only surviving data is
`.beads/issues.jsonl`, a git-tracked passive export holding 335 issues, last written
2026-09-29 21:38 (`a807d7c4`), i.e. two days stale. Meanwhile `git ls-remote origin`
shows the real database is alive on disroot at `refs/dolt/data` (`f0f61398`). The
database was never lost — it was never *cloned back*. The cause is a typo in
`.beads/config.yaml:56`: `sync.remote: "git+ssh://git.disroot.org/..."` is missing
the `git@` user, so bd derives `egkuznet@git.disroot.org` and every remote probe dies
with `Permission denied (publickey)`. Confirmed by dry-run: with `git@` inserted, the
plan flips from `jsonl-import` to `clone from remote`.

**The second database.** `~/thoughts/.beads` is healthy: 68 issues (prefix `stellar-`),
20 memories, all five git hooks installed, `core.hooksPath` wired, auto-backup running
every 15m (last: 2026-10-01T08:57Z). It has no Dolt remote, so its state is local-only
on this disk.

**The drift.** The two sets are disjoint by ID and by topic — `my-little-flake-*` covers
flake/config/desktop work, `stellar-*` covers ip-rotator and host work. The repo's 335
JSONL issues are *behind* the 394 actually on the remote, so any decision made from the
JSONL mirror alone would be working from stale data.

**End state.** One tracker: `my-little-flake`, holding 462 issues (394 recovered +
68 migrated) and 20 memories, pushed to disroot so it survives a wiped `~`. `~/thoughts`
keeps its notes but loses its beads database. The three wrong doc claims get corrected
so future sessions stop repeating them.

## Approach

Steps 1–4 are strictly ordered (each depends on the previous). Steps 5–6 are independent
of each other and of 1–4; do them after 4 lands.

### 1. Repair the repo's `sync.remote` and recover the real database

`my-little-flake/.beads/config.yaml` line 56 — change the URL to carry the SSH user:

```yaml
sync.remote: "git+ssh://git@git.disroot.org/me/my-little-flake.git"
```

This is the one-character-class fix that unblocks everything downstream. Verified:
`bd bootstrap --dry-run` reports `clone from remote` with this URL, versus
`import from git-tracked JSONL` without it.

Then, from the repo root:

```bash
chmod 700 .beads          # bd warns on every command at 0755
bd bootstrap --yes
```

Bootstrap detects `sync.remote` points at a git repo, verifies `refs/dolt/data`
(24,309 chunks, ~6s), clones, and **auto-wires the Dolt remote named `origin`** —
`bd dolt remote list` afterwards shows it, so no `bd dolt push --yes` is needed.

Do **not** run `bd init`, `bd init --reinit-local`, or `bd init --force` here. Per
`bd help init-safety`, those mint or re-mint a `project_id` and risk discarding the
remote's Dolt history. `bootstrap` is the documented non-destructive path for exactly
this failure. Do not hand-edit `.beads/metadata.json`.

**Expected after this step:** `bd stats` reports 394 total / 36 open / 72 in_progress /
4 blocked / 286 closed. If you see 335, you cloned nothing and are reading the JSONL —
stop and re-check step 1's URL.

### 2. Import the `~/thoughts` issues and memories

From `~/thoughts`, produce the export first — 68 issues + 20 memories:

```bash
bd export --include-memories > /tmp/thoughts-export.jsonl
```

Then import into the repo DB (run from the repo root, so bd resolves
`my-little-flake/.beads`, not `~/thoughts/.beads`):

```bash
bd import /tmp/thoughts-export.jsonl
```

`bd import` has upsert semantics and detects `_type":"memory"` lines automatically,
routing them to `bd remember`. Verified on a scratch clone: `Would import 68 issues
(68 new, 0 updated, 0 unchanged) and 20 memories`. A second identical import reports
`68 unchanged` — idempotent, so a re-run is safe and costs nothing.

The `stellar-*` IDs are preserved as-is. Do not renumber them to the repo prefix: the
IDs are already referenced from notes in `~/thoughts` and from session history, and
rewriting them breaks those references for no gain. Two prefixes coexisting in one
database is expected and supported.

**Expected after this step:** `bd stats` reports 462 total / 76 open / 72 in_progress /
4 blocked / 314 closed / 72 ready.

### 3. Push bead state to disroot

From the repo root:

```bash
bd dolt push
git status
```

`bd dolt push` is safe now because bootstrap wired the `origin` Dolt remote. This is the
step that makes the tracker survive a `~` wipe — the 4.7G partition at 53% has already
corrupted an SQLite DB once. Note that `.beads/embeddeddolt/` is gitignored by
`.beads/.gitignore:5`; the Dolt data reaches disroot as `refs/dolt/data` on the git
remote, not as files in the commit.

### 4. Retire `~/thoughts`' beads database

`~/thoughts` keeps every note; only the tracker goes. In order:

1. Confirm the export is complete and the import landed: from the repo,
   `bd list --status=open | grep -c 'stellar-'` must be > 0, and
   `bd recall stellar-agent-self-sudo` must print the owner-instruction memory.
   Only then delete anything.
2. Uninstall the git hooks and clear the hooks path — otherwise every `git` command in
   `~/thoughts` invokes hooks that reference a deleted directory:
   ```bash
   cd ~/thoughts
   git config --unset core.hooksPath
   rm -f .git/hooks/pre-commit .git/hooks/post-merge .git/hooks/pre-push \
         .git/hooks/post-checkout .git/hooks/prepare-commit-msg
   rm -rf .beads
   ```
   Verified: a `hooksPath` pointing at a missing directory makes `git commit` fail, so
   step 2 must precede step 3's `rm -rf`.
3. Remove the tool-managed bd wiring so no editor keeps shelling out to a dead
   workspace. Delete `.claude/settings.json` (its `SessionStart` hook runs
   `bd prime --hook-json`), `.cursor/hooks.json`, `.cursor/rules/beads.mdc`,
   `.codex/`, and `.agents/skills/beads/`. Each is a thin wrapper around a bd
   subcommand; with no `.beads` they degrade to no-ops, but leaving them means every
   new session pays a pointless shell-out and the SessionStart hook returns empty
   context.
4. Strip the generated blocks from `~/thoughts/AGENTS.md` — everything between
   `<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:1105d646 -->` (line 79) and
   its matching `<!-- END BEADS INTEGRATION -->`, plus the whole
   `<!-- BEGIN BEADS CODEX SETUP ... -->` block that follows it. Apply the same removal
   to `~/thoughts/CLAUDE.md`, which carries the same generated content (it is a
   separate file, not a symlink — mirror the edit).
5. Rewrite the hand-written `## bd gotchas this repo actually hits` section
   (`AGENTS.md:19-36`) — it is now entirely wrong. Replace with a short note that
   tracking moved to `my-little-flake`, that `bd` must be run from that repo, and that
   `~/thoughts` is notes-only. Keep the surviving host facts (the `bd edit` / no-TTY
   warning and the `bd remember` guidance remain true wherever bd runs).
6. Commit and push from `~/thoughts` — its remote is verified reachable, so notes are
   not machine-local:
   ```bash
   cd ~/thoughts
   git add -A
   git commit -m "chore(beads): retire local tracker, moved to my-little-flake"
   git pull --rebase && git push
   ```

### 5. Correct the two host instruction files

Both live on the external volume via symlink
(`/home/egkuznet/.omp/agent/` → `/media/egkuznet/External/agents/omp-home/agent/`).
Edit the symlinked targets; the symlinks resolve to the same inode.

`~/.omp/agent/APPEND_SYSTEM.md` — this is the block injected as **User Instructions**
and the primary source of the confusion. Two fixes:

- Lines 38-40 claim bd must be run "from `~/thoughts` only" and that any other cwd
  exits with `No active beads workspace found`. Both false after step 4. Rewrite to:
  run `bd` from `~/my-little-flake`; `~/thoughts` is notes-only.
- Lines 48-49 claim `~/thoughts` has "**no git remote**" so push "will fail". Verified
  false — `origin` is `ssh://git@git.disroot.org/me/thoughts.git` and `git ls-remote`
  returns `af19d819`. Replace with the accurate statement: the remote exists and is
  reachable; what was local-only was the *Dolt* state, which is now pushed.

`~/.omp/agent/AGENTS.md` — same two claims appear at lines 66-68 and 76-81. Line 74's
"`~/thoughts` is the only intended workspace" and line 76's remote claim need the same
correction. Note this file is the *newer* one (2026-10-01 06:28 vs 2026-09-30 14:44)
and already partly self-corrected on the remote point; the `bd`-only-in-thoughts claim
at 66-68 is still wrong.

Keep the no-TTY, no-sudo, 4.7G-partition, and dbus content in both files — all verified
true and unrelated to beads.

### 6. Fix the repo's own AGENTS.md workflow block

`my-little-flake/AGENTS.md` lines 204-231 (inside the `BEGIN/END BEADS INTEGRATION`
block, `profile:full`) mandate `bd dolt push` + `git push` at every session end and
declare work incomplete until push succeeds. Two problems: the block is
tool-generated and overwritten wholesale by `bd setup`, and step 8 points at
`~/Documents/Notes/Agent-Knowledge.md`, which **does not exist** on this host.

- Regenerate the block with `bd setup opencode` rather than hand-editing between the
  markers, per the file's own instruction at `AGENTS.md:38-42` in the `~/thoughts`
  copy. Hand-written guidance must live *outside* the markers or it will be lost.
- If a `profile:full` block (mandatory push) is not what you want — the
  `~/thoughts` copy uses `profile:minimal` and its own text says a push is a policy
  call, not automatic — regenerate with the minimal profile and keep hand-written
  session-close text outside the markers. Do not leave both variants in the file.
- Drop the `Agent-Knowledge.md` write-back step, or create the file first. As written
  it sends every session to a nonexistent path.

Also set the repo role so the GH#2950 warning stops on every command:

```bash
cd ~/my-little-flake && git config beads.role maintainer
```

## Critical files & anchors

- `my-little-flake/.beads/config.yaml:56` — the malformed `sync.remote` missing `git@`;
  the single line whose fix determines whether recovery clones or falls back to stale JSONL.
- `my-little-flake/AGENTS.md:204-231` — tool-generated `Session Completion` block
  mandating unconditional push and referencing a nonexistent notes file; regenerate, do not hand-edit.
- `~/thoughts/AGENTS.md:19-36` — hand-written bd gotchas, every claim stale after this change.
- `~/thoughts/AGENTS.md:79-131` — the `BEGIN/END BEADS INTEGRATION` and CODEX SETUP blocks to delete.
- `~/.omp/agent/APPEND_SYSTEM.md:38-49` — the injected User Instructions block; the
  two false claims live here.

## Verification

Run from `~/my-little-flake` unless stated. Every check below is a fresh invocation
whose output is the evidence — no check may be satisfied by a test or asset you edited.

1. **Database is real, not the JSONL mirror.**
   `bd stats` → `Total Issues: 462`, `Open: 76`, `In Progress: 72`, `Blocked: 4`,
   `Closed: 314`. A total of 335 means you are reading `.beads/issues.jsonl`, not a database.

2. **The migrated set is present and queryable.**
   `bd show stellar-5r0` → the ip-rotator SSE-framing issue with a non-empty description.
   `bd list --status=open | grep -c 'stellar-'` → greater than zero.
   `bd ready | head` → lists `stellar-*` and `my-little-flake-*` IDs interleaved.

3. **Memories survived the move.**
   `bd recall stellar-agent-self-sudo` → prints the owner-instruction text about running
   sudo-gated actions via the passless path. `bd recall cluster-vs-stellar-hosts` → prints
   the host-distinction memory.

4. **Dependency edges were not flattened by the import.**
   `bd show my-little-flake-wm0a` (the staged-SSH-private-key issue) → its
   `discovered-from` edge to `my-little-flake-eghx` is present. A scratch clone showed
   148 issues carrying dependency edges post-import; the count must not drop to 0.

5. **Bead state is off-machine.**
   `bd dolt push` then `git ls-remote origin | grep refs/dolt/data` → prints a ref hash,
   proving the 462 issues and their Dolt history live on disroot, not just in
   `~`'s 4.7G partition.

6. **The retired workspace no longer intercepts anything.**
   From `~/thoughts`: `bd list` → `Error: no beads database found` (expected, harmless);
   `git config --get core.hooksPath` → empty; `git commit --allow-empty -m probe` →
   **succeeds** with no hook error. Then `git reset --hard HEAD~1` to drop the probe.
   Also confirm no `~/thoughts/.beads` exists: `ls -d ~/thoughts/.beads` → `No such file or directory`.

7. **The corrected instructions no longer lie.**
   `grep -n 'no git remote' ~/.omp/agent/APPEND_SYSTEM.md ~/.omp/agent/AGENTS.md` → no
   matches. `grep -n 'only' ~/.omp/agent/APPEND_SYSTEM.md` → does not claim `~/thoughts`
   is the sole bd workspace.

8. **A fresh session gets beads context from the right place.**
   `cd ~/my-little-flake && bd prime | head -20` → non-empty workflow context naming the
   `my-little-flake` prefix. `cd ~/thoughts && bd prime --hook-json` → valid JSON with
   empty `additionalContext` and exit 0 (the documented no-workspace behavior), not a crash.

## Assumptions & contingencies

- **Backup before deletion.** The 4.7G `~` partition has corrupted a DB before. Before
  step 4's `rm -rf .beads`, confirm `~/thoughts/.beads/backup/` exists and
  `bd backup status` (run in `~/thoughts`) reports a recent `Last backup`. If it does
  not, run `bd backup sync` first. If step 4 must be abandoned midway, the data is
  still recoverable: `bd bootstrap` in `~/thoughts` restores from `.beads/backup/*.jsonl`.
- **If `bd bootstrap` in step 1 fails to clone** (e.g. the disroot key is unavailable),
  do **not** fall back to `bd init --from-jsonl` — that yields the stale 335-issue
  mirror and silently discards the 59 newer issues on the remote. Stop, report the exact
  `bd bootstrap` error, and leave the repo untouched; the JSONL on disk is unchanged
  either way, so nothing is lost by waiting.
- **If the import reports a prefix conflict** or any non-zero `SkippedDependencies`
  count, do not force it. `bd import` is upsert-based and idempotent; capture the
  reported counts and compare against the 68/20 baseline before accepting.
- **`bd dolt push` may need `--yes`.** Bootstrap normally wires the remote itself. If
  `bd dolt remote list` is empty after bootstrap, run `bd dolt push --yes` to adopt the
  remote derived from git origin. Do not use `--force`; it overwrites remote history.
- **If `bd setup opencode` rewrites more of `my-little-flake/AGENTS.md` than the beads
  block**, review with `git diff` before committing. Hand-written content outside the
  markers should survive; if it does not, restore those hunks from `git` and move that
  guidance outside the marker range.
- **`~/thoughts` notes keep referring to `stellar-*` IDs.** That is intentional — the IDs
  moved with the issues. Any note telling a future reader to "run `bd` from
  `~/thoughts`" is now stale; sweep `~/thoughts/tickets/` and `~/thoughts/plans/` for
  that phrasing and fix in place if found.
