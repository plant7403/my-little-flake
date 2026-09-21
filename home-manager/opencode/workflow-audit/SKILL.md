---
name: workflow-audit
description: "Weekly (or on-demand) read-only health audit of the opencode workflow on stellar: plugin pin drift, skill freshness, session hygiene, tokenscope review, eval harness state, bd hygiene, rebuild-agent health, cost observability. Produces bd-ready findings; applies NO fixes."
version: 0.2.0
---

# Workflow Audit

Recurring read-only audit of the opencode agent workflow. On-demand trigger:
ask opencode to "run the workflow-audit skill". Weekly cadence: run every
Monday (or after any plugin/model/preset change) — no systemd timer exists by
explicit owner choice (skill, not timer).

## Rules

- READ-ONLY. Never edit config, rotate secrets, close issues, or restart units.
- Never print secret values (`GRAFANA_SERVICE_ACCOUNT_TOKEN`, `SOPS_AGE_KEY`,
  `/run/secrets/*`). Length/masked presence checks only.
- Findings only: emit bd-ready rows (title + file ref + severity), apply nothing.
- Preferred data path: `home-manager/opencode/workflow-audit/CHECKLIST.md`
  (ships beside this file at `~/.config/opencode/skills/workflow-audit/`).

## Procedure

1. Work through CHECKLIST.md top to bottom, one section at a time.
2. For each item record the exact command run and a PASS/FAIL verdict against
   the bar stated in the checklist.
3. Collect every FAIL (plus notable PASS-with-caveat) as a finding row:
   `title | file:line ref | severity (P0-P4 matching bd priorities)`.
4. For CHECKLIST §8 (cost observability) record the tokenscope burn, the
   OTel endpoint presence (`curl -s http://localhost:8428`), and the
   session-count-vs-burn heuristic — findings only, no tuning.
5. Write the report to `.omo/evidence/<track>/workflow-audit-<date>.md`
   (dry-run section first: commands + verdicts, then findings table).
6. Stop there. Do NOT fix, commit, or rebuild — file bd issues for follow-up.

## Report skeleton

```md
# workflow-audit <date> (dry-run, read-only)
## Verdicts
- [plugin-pins] PASS/FAIL — <one line>
- [cost] PASS/FAIL — <one line>
...
## Findings (bd-ready)
| # | Title | Ref | Severity |
|---|-------|-----|----------|
| 1 | ... | path:line | P2 |
```

## Wiring (for maintainers)

- Skill body: `home-manager/opencode/workflow-audit/SKILL.md`, wired via
  `programs.opencode.skills.workflow-audit = builtins.readFile ...` in
  `home-manager/opencode.nix` (mirrors the inline `skills.nixos` pattern).
- Checklist ships alongside via
  `xdg.configFile."opencode/skills/workflow-audit/CHECKLIST.md"`.
- Never edit `~/.config/opencode/skills/workflow-audit/` directly — it is a
  nix-store symlink; edit the repo sources and rebuild via
  `sudo -n systemctl start nixos-rebuild-agent`.
