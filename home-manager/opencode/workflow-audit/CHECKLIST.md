# Workflow-Audit Checklist (read-only)

Run top to bottom. Each item: exact command + PASS/FAIL bar. No fixes.

## 1. Plugin health + serial-hook budget

- `nix-instantiate --parse home-manager/opencode.nix > /dev/null`
  PASS: parses. FAIL: syntax error (file:line from output).
- Count `@latest` / floating pins in `settings.plugin`
  (`home-manager/opencode.nix:20-55`):
  `rg -n '@latest|:latest' home-manager/opencode.nix`
  PASS: zero floating pins. FAIL: each floating pin is a finding
  (reproducibility risk — pin to an exact version).
- Hook/serial surface: list plugins known to register hooks
  (opencode-froggy hooks, plugin-otel serial exporter):
  `rg -n 'froggy|otel|hook' home-manager/opencode.nix`
  PASS: hook-emitting plugins enumerated and budgeted (each adds serial
  latency to every agent turn). FAIL: unknown/new hook source unaccounted.

## 2. Skill list freshness

- `ls ~/.config/opencode/skills/` vs `programs.opencode.skills` attrs and
  `home-manager/opencode-agentic.nix:15-29` agent/command maps.
  PASS: every deployed skill dir traces to exactly one repo source; no
  orphan dirs. FAIL: orphan or missing skill (name it).
- Spot-check `home-manager/opencode/oh-my-opencode-slim.json` preset models
  against `home-manager/opencode.nix:14-15` (`model`/`small_model`).
  PASS: agree. FAIL: drift (cite both lines).

## 3. Session hygiene

- `opencode session list 2>&1 | head -20`
  PASS: < 15 sessions, titles meaningful. FAIL: `autotitle-temp` junk or
  > 15 stale sessions (list IDs for cleanup follow-up).

## 4. Tokenscope review

- Confirm tokenscope plugin + command wired:
  `rg -n 'tokenscope' home-manager/opencode.nix home-manager/opencode-plugins/package.json`
  PASS: plugin pinned AND `xdg.configFile."opencode/command/tokenscope.md"`
  present. FAIL: either side missing.

## 5. Eval harness state

- `ls home-manager/opencode/eval/` — each `*.json` must reference a plugin
  that is still live in `settings.plugin`.
  PASS: all referenced plugins live (or the json is marked retired).
  FAIL: eval file trials a removed/replaced plugin (e.g. token-monitor
  superseded by tokenscope, ascii disabled) — cite file.

## 6. bd hygiene

- `bd lint 2>&1 | head -10` → PASS: zero warnings. FAIL: count + top 5
  offending IDs (missing acceptance criteria / repro).
- `bd stale 2>&1 | head -5; bd orphans 2>&1 | head -5`
  PASS: no stale, no orphans. FAIL: list them.

## 7. Rebuild-agent health

- `systemctl is-active nixos-rebuild-agent`
  PASS: `inactive` (idle, last run clean — confirm with
  `journalctl -u nixos-rebuild-agent --since '7 days ago' -p err` empty).
  FAIL: `failed`/`activating` stuck, or error lines in the journal
  (cite timestamps, no fixes).

## Findings format (bd-ready rows)

`Title | file:line ref | severity` — severity uses bd priorities
(P0 critical … P4 backlog). Example:
`opencode-session-switch floats @latest | home-manager/opencode.nix:30 | P2`.
