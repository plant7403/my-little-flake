---
name: omp-reflect
description: Review recent omp work on this machine/repo, find repeated friction, and propose the smallest useful improvement (managed skill, opencode skill, omp config change, MCP server, or playbook). Use when the user asks to reflect on omp usage, improve the omp setup from actual evidence, or turn repeated omp friction into a reusable asset.
version: 0.1.0
---

# OMP Reflect

Orchestrator-only learning loop for omp (oh-my-pi) work on this machine and
repo. Looks back over omp sessions, `.omo` continuity state, bd history, and
lemma/mnemopi memory, then recommends the smallest useful improvement — or
nothing, when evidence is weak. Adapts the opencode `/reflect` contract to
omp-native evidence and omp-native delivery paths.

## Rules

- Evidence-driven, conservative: no asset without ≥2 occurrences, stable
  inputs, clear output, and a clear stopping condition — unless the user
  explicitly asks for that exact reusable workflow.
- Propose before changing. The user approves the asset list first; only then
  scaffold. (Creating this skill itself was the explicitly requested edit.)
- Smallest useful form wins: managed skill > opencode skill > prompt/config
  rule > MCP server > playbook > custom agent. Never forge an agent when a
  skill suffices; never a skill when a playbook suffices.
- Overlay only: never fork-edit upstream tracks, bundled omp agents, or
  another lane's files. New capability = new file + wiring line.
- New files under `home-manager/opencode/` must be `git add`ed before any
  eval/rebuild check, else the flake cannot see them.
- Secret-text ban: key names and lengths only, never values, in proposals,
  scaffolds, evidence, or commit messages.
- Hard stops: secrets/NOPASSWD drift, store embedding, data-loss without
  rollback, owner-explicit gates. Everything else is solvable.
- Never auto-rebuild from an agent session (`sudo -n systemctl start
  nixos-rebuild-agent` fails with `no new privileges`): report the
  owner-gated rebuild command and stop.

## Procedure

1. Inventory existing assets FIRST (avoids near-duplicates):
   - Opencode skills (auto-visible in omp via `skills.customDirectories`):
     `ls ~/.config/opencode/skills/` + repo sources
     `home-manager/opencode/*/SKILL.md`.
   - User skills: `ls ~/.agents/skills/` (lemma, terminal-browser).
   - Omp config surface: `home-manager/omp.nix` (`modelRoles`,
     `task.agentModelOverrides`, `skills.customDirectories`, MCP-adjacent
     keys) + `~/.omp/agent/mcp.json` (server definitions live ONLY here) +
     `~/.omp/agent/models.yml` (provider/model registry).
   - Bundled omp agents + frontmatter pins (scout/sonic `@smol`, reviewer
     `@slow`, `task` `@task`) and `~/.omp/agent/extensions/`.
   - Managed skills already learned: `ls ~/.omp/agent/managed-skills/`
     (absent = none yet; autolearn creates it).

2. Gather omp evidence, newest-first, bounded (never dump whole stores):
   - Sessions: `ls ~/.omp/agent/sessions/` per project slug, then tail only:
     `tail -c 8000 <session>.jsonl` or one-line-per-message summary via
     `python3 -c` JSON parsing. Cap at ~10 recent sessions; note
     goal/success/frictions per session.
   - Continuity: `.omo/boulder.json` → active plan `.omo/plans/*.md` →
     ledger tail (`tail .omo/start-work/ledger.jsonl`) → active notepads
     under `.omo/notepads/`.
   - Issues: `bd ready --json`, recent closes (`bd list --json | head`),
     and any `[~]` blocked-todo evidence notes under `.omo/evidence/`.
   - Memory: `recall` lemma for the focus area (never re-derive saved
     facts); `~/.omp/agent/memories/mnemopi` presence check only.
   - Config drift: `git status --short` + `git diff --stat` for uncommitted
     omp.nix work from parallel lanes (do NOT touch their files).

3. Find repeated patterns. Strong signals:
   - Same command/lookup sequence across ≥2 sessions (e.g. repeated
     registry check before model pick, repeated `grep` for the same module).
   - Same specialist routing decision repeatedly needed (delegable to a
     `task.agentModelOverrides` pin or a prewalk/advisor tweak).
   - Same project rule re-explained to the model (belongs in a skill or
     managed skill, not the prompt).
   - Repeated failures from a missing instruction, tool, or permission
     boundary (MCP server absent, skill undiscovered, role fallback silent).
   - Session-shape costs: premature compaction (window mismatch), 429
     bursts from fan-out collisions, advisor/prewalk noise.

4. Score each candidate (frequency × cost × risk × stability − coverage):
   skip when one-off, ambiguous, sensitive, already covered, or when
   `create nothing` is the honest answer.

5. Map each surviving candidate to its smallest delivery path:

   | Problem shape | Deliver as | Repo path |
   |---|---|---|
   | Turn-level procedure the model should follow | Managed skill (`learn` / `manage_skill`) | `~/.omp/agent/managed-skills` (runtime-owned; record the `learn` call, never hand-edit) |
   | Reusable workflow for both opencode + omp | Opencode skill file + one wiring line (lights up in omp via the `customDirectories` bridge as `/skill:<name>`) | `home-manager/opencode/<dir>/SKILL.md` + `skills.<name>` in `home-manager/opencode.nix` |
   | Model routing / fallback / fleet behavior | omp.nix change (`modelRoles`, `retry.fallbackChains`, `task.*`, `advisor.*`, `compaction.*`) | `home-manager/omp.nix` |
   | Missing tool capability | MCP server definition | `home.file.".omp/agent/mcp.json"` block in `home-manager/omp.nix` |
   | Human process too light to automate | Project playbook / docs note | `docs/` or `.omo/notepads/` (never a skill) |

6. Present the proposal compactly and wait for approval:

   ```text
   Found N strong candidates and M weak ones.

   Recommended:
   - <asset> (<form>): <one-line purpose> because <evidence, frequency>.
   - ...

   Skip:
   - <candidate> because <one-off | covered by <existing> | needs <evidence>>.

   Proceed with the recommended scaffolds?
   ```

7. On approval, scaffold each asset via its path above, then verify per path:
   - `.nix` touched → `nix-instantiate --parse <file>` + `nixfmt --check
     <file>` + `rg -n '<name>'` proving source + wiring lines exist.
   - Never tree-wide `nix fmt` on a dirty shared tree; commit only on
     explicit request, with an explicit pathspec of only this lane's files,
     verified by `git show --stat HEAD` (contain a swept
     `.beads/issues.jsonl` via `reset --soft` + `restore --staged`, never
     amend a pushed commit).
   - Report the owner-gated rebuild (`systemctl start nixos-rebuild-agent`
     from outside the agent session + `journalctl` watch). New skills apply
     on the next omp run; `config.yml`-level changes need the rebuild.

## Output Format

```text
Findings
- <workflow>: evidence, frequency/confidence, recommended form.

Recommended changes
- <asset> (<form>, <repo path>): one-line purpose, why smallest.

Skipped
- <candidate>: why not worth packaging now.

Needs more evidence
- <candidate>: what would make it actionable.
```

If nothing qualifies: `No strong repeated omp workflow found. I would not
add or change any reusable assets yet.`

## Wiring (for maintainers)

- Skill body: `home-manager/opencode/omp-reflect/SKILL.md`, wired via
  `programs.opencode.skills.omp-reflect = builtins.readFile
  ./opencode/omp-reflect/SKILL.md;` in `home-manager/opencode.nix`
  (mirrors the `skills.workflow-audit` pattern).
- No omp-side wiring needed: `skills.customDirectories =
  [ "/home/inti/.config/opencode/skills" ]` in `home-manager/omp.nix`
  exposes every opencode skill to omp as `/skill:<name>` (zero-copy,
  no drift). Never edit `~/.config/opencode/skills/omp-reflect/` directly
  — nix-store symlink; edit repo sources and rebuild.
- Relationship: opencode `/reflect` mines opencode sessions + slim assets;
  `workflow-audit` is a read-only checklist that fixes nothing; this skill
  mines omp sessions + `.omo`/bd/lemma and scaffolds the fix. Complementary,
  not overlapping.
