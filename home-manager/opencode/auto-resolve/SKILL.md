---
name: auto-resolve
description: Autonomy-first issue solver for stellar opencode runs. Assume defaults, log assumptions, solve end-to-end with zero mid-work questions. Design clarifications happen once upfront; after work starts, proceed until done/ready. Stops only for hard safety blockers (secrets, NOPASSWD/store leaks, data-loss without rollback, owner-explicit gates).
version: 0.1.0
---

# Auto-Resolve

Solve the track without mid-run interruptions. Ask upfront, then act until ready.

## Rules

- Design clarifications happen ONCE, BEFORE work starts (1-5 questions via
  the `question` tool, recommended defaults marked). After work starts,
  NEVER ask: "should I continue?", "want me to proceed?", "can you run X?",
  or any progress-confirmation question. Proceed on stated defaults.
- Assume-and-log: when a non-blocking gap remains after the upfront gate,
  write it as a numbered assumption (`.omo/evidence/<track>/assumptions.md`
  or the bd issue notes) and proceed. Never stall on a guessable default.
- Hard stops ONLY (everything else is solvable in-session):
  1. secret values (would print/store a token, key, credential),
  2. NOPASSWD scope drift beyond `modules/nixos/passless.nix`,
  3. secret material interpolated into `/nix/store`-visible strings,
  4. data-loss / no-rollback ops (wipe, slot-write, migration without backup),
  5. an explicit owner gate already on record (FIDO-present, reboot-test, admin rotation).
- On a hard stop: do NOT abandon the track. Finish all solvable work, mark
  the blocked item `- [~]` (never `[x]`, never silent `[ ]`), write the
  4-section degraded note under `.omo/evidence/<track>/`, file a bd
  follow-up with acceptance criteria, and keep going on the rest.
- No user-task handoffs mid-run: never ask the owner to run a command, type
  a secret, plug a key, reboot, or approve a mid-step. Batch such items as a
  READY-list at the end with exact resume recipes.
- Never leave silent unfinished work: every started item ends `done`, or
  `[~]` + evidence path + bd ID. No "I stopped here, tell me to continue".
- Secret-text ban: never place a secret value, token, key, or credential in
  edits, evidence, logs, or commit messages. Length-only or boolean checks.

## Procedure

1. Upfront gate (once): score ambiguity 0-5 (see `command/spec.md` scale),
   ask must-have questions via the `question` tool, restate assumptions +
   what done looks like in 1-3 sentences, then START. No re-asking later.
2. Execute: track via bd (`bd update <id> --claim`), one `in_progress` item
   at a time. Read-only recon first (Read, Glob, Grep, `git status/diff`,
   `nix-instantiate --parse` probes) — then edits.
3. Mid-run blocker test per item: solvable? solve + verify. Hard stop?
   degraded-note + bd follow-up + `[~]`, continue with the next item.
4. Verify each unit: `lsp_diagnostics` on changed files; build/test commands
   for the touched area; `nixfmt --check` on touched `.nix` (never tree-wide
   `nix fmt` on a dirty shared tree).
5. Finish: report `Done` or `Ready` with assumptions list, per-item verdicts,
   and any `[~]` + bd IDs + resume recipes. Follow the session-close protocol
   (commit with explicit pathspec, push) when code changed — never end with
   "ready to push when you are".

## Report skeleton

```md
# auto-resolve <track> — Done|Ready (n done, m blocked)
## Assumptions (upfront, logged)
1. ...
## Verdicts
- [done|~] <item> — <one line + evidence path>
## Blockers (bd-ready, hard-stop only)
| # | Title | Evidence | Severity |
|---|-------|----------|----------|
```

## Wiring (for maintainers)

- Skill body: `home-manager/opencode/auto-resolve/SKILL.md`, wired via
  `programs.opencode.skills.auto-resolve = builtins.readFile ...` in
  `home-manager/opencode.nix` (mirrors the `skills.workflow-audit` pattern).
- Overlay on `command/spec.md`: spec file stays untouched. This skill inverts
  the default per-track (autonomous after one upfront gate) instead of
  editing the Socratic gate.
- Never edit `~/.config/opencode/skills/auto-resolve/` directly — it is a
  nix-store symlink; edit the repo sources and rebuild via
  `sudo -n systemctl start nixos-rebuild-agent`.

## Stellar lane hygiene (distilled Sep-20, reflect)

- Hook-trap commits: always commit with an explicit pathspec (never bare
  `git add .` / `git commit` on the shared tree). After EVERY commit run
  `git show --stat HEAD`; if `.beads/issues.jsonl` was swept in, contain via
  `git reset --soft HEAD~1` + `git restore --staged .beads/issues.jsonl` +
  re-commit with `--no-verify` (never amend a pushed/shared commit).
- Quota failover: on free-quota/429 errors, downgrade the lane category to
  `quick` with a tight prompt before retrying. Never trust the automatic
  fallback chain unchecked — model IDs with a wrong prefix (e.g. `opencode/`
  on models that need bare IDs) fail with ModelNotFound and burn the lane.
- `snip` limits: `snip` only wraps single simple commands — never loops,
  conditionals, builtins, or pipes. Call `bd`/`journalctl` directly for those.
- Stale switch gate: before triggering `nixos-rebuild-agent`, check
  `systemctl show nixos-rebuild-switch-to-configuration -p LoadState`;
  a loaded/failed transient from a prior run fails the next switch at the
  end of a full build — it needs an owner `reset-failed`/reboot first.
