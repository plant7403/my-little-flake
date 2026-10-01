---
name: skill-forge
description: Dynamic skill/agent/command scaffolder for the stellar opencode workflow. Scaffolds a new SKILL.md (plus optional command file or oh-my-openagent agent role), then auto-wires it into home-manager/opencode.nix (and oh-my-openagent.jsonc for new agent roles) with nix-instantiate --parse + nixfmt --check verify. Overlay only — never fork-edits upstream tracks.
version: 0.1.0
---

# Skill-Forge

Create new skills, commands, and agent roles declaratively — then wire them live.

## Rules

- One upfront shape question max (skill vs command vs agent role, model tier
  if a new agent). After that, proceed with zero mid-work questions per the
  `auto-resolve` skill: assume, log, finish.
- Overlay only: never fork-edit upstream files (`command/spec.md`,
  `command/review-security.md`, plugin-owned skills). New capability = new
  file + wiring line.
- New files under `home-manager/opencode/` (or `home-manager/opencode/command/`)
  must be `git add`ed before any eval/rebuild check, else the flake cannot see them.
- Shared-tree hygiene: commit with an explicit pathspec of only this lane's
  files; after every commit verify with `git show --stat HEAD` (contain a swept
  `.beads/issues.jsonl` with `reset --soft` + `restore --staged`, never amend
  a pushed commit).
- Hard stops (same as `auto-resolve`): secret values, NOPASSWD drift, store
  embedding, data-loss without rollback, owner-explicit gates. Everything else
  is solvable — scaffold it.
- Secret-text ban: key names and lengths only, never values, in scaffolds,
  evidence, or commit messages.

## Procedure

1. Decide shape (skill | command | agent role). Skill = auto-loaded
   capability (`programs.opencode.skills.<name>`); command = slash-invoked
   (`opencode/command/<name>.md` via `xdg.configFile`); agent role = new entry
   under `agents` in `home-manager/opencode/oh-my-openagent.jsonc`.
2. Scaffold from the template below into its new file. Keep frontmatter
   (`name`, `description`, `version: 0.1.0`), a Rules section, a numbered
   Procedure, and a Wiring section naming the exact repo source paths.
3. Auto-wire:
   - Skill: add `skills.<name> = builtins.readFile ./opencode/<dir>/SKILL.md;`
     next to `skills.workflow-audit` in `home-manager/opencode.nix`. If the
     skill ships a `references/` dir, also add the matching
     `xdg.configFile."opencode/skills/<name>/references"` block (recursive).
   - Command: add `xdg.configFile."opencode/command/<name>.md" = { source =
     ./opencode/command/<name>.md; };` in `home-manager/opencode.nix`.
   - Agent role: add `agents.<role>` in `oh-my-openagent.jsonc` with `model`
     (Zen free IDs only: `opencode/muse-spark-1.3-contributor-free` high tier,
     `opencode/big-pickle` low tier), `reasoning` (`high`/`medium`/`low`),
      `fallback_models` (second direct-Console free model FIRST; no proxy
      entries — text-only proxies lack agentic tool use), and `skills`
     (`["*"]` for orchestrators only, explicit list otherwise). Inspect the
     jsonc with `rg` only, never `python json.load` (comments break it).
4. Verify: `nix-instantiate --parse home-manager/opencode.nix`,
   `nixfmt --check` on touched `.nix` files, `rg -n '<name>'` to prove both
   the source file and the wiring line exist. Never tree-wide `nix fmt` on a
   dirty shared tree.
5. Report: files created, wiring lines added, verify outputs, and the
   owner-gated rebuild command
   (`sudo -n systemctl start nixos-rebuild-agent` + `journalctl` watch).
   Never auto-rebuild from the agent session.

## New-skill template

```md
---
name: <name>
description: <one line: when to load + what it does>
version: 0.1.0
---

# <Title>

<One paragraph: goal.>

## Rules

- <Absolute constraint 1>
- Secret-text ban: never place secret values in scaffolds or logs.

## Procedure

1. <Step 1>
2. <Verify + report; no silent unfinished work.>

## Wiring (for maintainers)

- Skill body: `home-manager/opencode/<dir>/SKILL.md`, wired via
  `programs.opencode.skills.<name>` in `home-manager/opencode.nix`.
- Never edit `~/.config/opencode/skills/<name>/` directly — nix-store
  symlink; edit repo sources and rebuild.
```

## Wiring (for maintainers, this skill itself)

- Skill body: `home-manager/opencode/skill-forge/SKILL.md`, wired via
  `programs.opencode.skills.skill-forge = builtins.readFile ...` in
  `home-manager/opencode.nix` (mirrors the `skills.workflow-audit` pattern).
- `sisyphus` (`skills: ["*"]` in `oh-my-openagent.jsonc`) picks up forged
  skills automatically — no jsonc change needed unless forging a new agent role.
