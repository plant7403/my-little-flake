# Workflow-Audit Checklist (read-only)

Run top to bottom. Each item: exact command + PASS/FAIL bar. No fixes.

## 1. Plugin health + serial-hook budget

- `nix-instantiate --parse home-manager/opencode.nix > /dev/null`
  PASS: parses. FAIL: syntax error (file:line from output).
- Count `@latest` / floating pins in `settings.plugin`
  (`home-manager/opencode.nix:165-200`):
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
- Spot-check `~/.config/opencode/oh-my-openagent.jsonc` role models
  against `home-manager/opencode.nix:59-60` (`model`/`small_model`).
  Expected values: `home-manager/opencode/jsonc/MERGE_EXPECTATIONS.md`.
  (The repo static `home-manager/opencode/oh-my-openagent.jsonc` is a
  stale mirror — never audit it; see my-little-flake-hfwd.)
  PASS: agree. FAIL: drift (cite both lines).

## 3. Session hygiene

- `opencode session list 2>&1 | head -20`
  PASS: < 15 sessions, titles meaningful. FAIL: `autotitle-temp` junk or
  > 15 stale sessions (list IDs for cleanup follow-up).
  Prune policy (my-little-flake-e1gs; execution is owner lane my-little-flake-4stv):
  delete `autotitle-temp` junk + 0-2-message stubs older than 7d; keep
  recent, working, and compacted lanes. Never prune another lane's
  active session without asking.

## 4. Tokenscope review

- Confirm tokenscope plugin + command wired:
  `rg -n 'tokenscope' home-manager/opencode.nix home-manager/opencode-plugins/package.json`
  PASS: plugin pinned AND `xdg.configFile."opencode/command/tokenscope.md"`
  present. PARKED (not FAIL): pin + command present but plugin commented
  in `settings.plugin` (opencode.nix:168, 1yc6 Phase-2) — see §8.
  FAIL: pin or command file missing.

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

## 7. Rebuild-agent health (live-deploy recipe)

- `systemctl is-active nixos-rebuild-agent`
  PASS: `inactive` (idle, last run clean — confirm with
  `journalctl -u nixos-rebuild-agent --since '7 days ago' -p err` empty).
  FAIL: `failed`/`activating` stuck, or error lines in the journal
  (cite timestamps, no fixes).
- `journalctl -u nixos-rebuild-agent --since '7 days ago' | rg -n 'Done\. The new configuration is'`
  PASS: latest `Done` line cites the new `/nix/store/<hash>-nixos-system-stellar-*`
  path (that store path is the deployed generation). FAIL: no `Done` line
  since the last trigger, or the run ended without one (cite last lines).
- `readlink /run/booted-system; readlink /run/current-system`
  PASS: `/run/current-system` matches the `Done` store path (booted may lag
  until reboot — mismatch is normal, not a finding). FAIL: current does not
  match the `Done` path (switch did not land — cite both readlinks).
- `which sops-mcp oh awww pi-mem pi-reflect; ls -la /run/current-system/sw/bin/sops-mcp`
  PASS: each expected binary resolves under `/run/current-system/sw/bin`
  (awww under `~/.nix-profile/bin` is fine); `ls -la` shows the symlink
  pointing into the new store closure. FAIL: binary missing from the new
  closure or symlink dangling (cite which output).
- `journalctl -u nixos-rebuild-agent --since '7 days ago' -p err`
  PASS: empty, or each error line triaged to a bd follow-up with acceptance
  criteria. FAIL: untriaged error lines (cite timestamps).
- jsonc rule: inspect the LIVE `~/.config/opencode/oh-my-openagent.jsonc` with
  `rg` only, never `python json.load` (jsonc has comments — the stdlib
  parser chokes on them). Never read the stale repo mirror for audit
  purposes (see §2).
  PASS: `rg` used. FAIL: `python json.load` attempted on a jsonc file.
- Stale-unit truth: `systemctl --user cat <unit>` (or `systemctl cat`) can
  show a stale loaded unit right after a switch — the nix-store `ExecStart`
  path (per `modules/nixos/passless.nix`) is the source of truth.
  PASS: verdicts cite the store `ExecStart` path, not the cached unit text.
  FAIL: stale unit text presented as live config.
  (History: role models migrated from the retired slim config, removed
  2026-09-19 — never present slim as live; the loader reads
  `oh-my-openagent.jsonc/json`.)

## 8. Cost observability

- Current-session burn via the tokenscope tool call (see
  `home-manager/opencode/command/tokenscope.md`): invoke the tokenscope
  tool, then read the per-category breakdown.
  PASS: tool returns a per-category burn for the current session.
  FAIL: tool unwired (plugin commented at
  `home-manager/opencode.nix:168`, command file absent) or returns no data
  (cite which side is missing).
- OTel metrics endpoint presence-only (`home-manager/opencode.nix:190-199`,
  `endpoint = "http://localhost:8428"`, `service.name=opencode`):
  `curl -s -o /dev/null -w '%{http_code}' http://localhost:8428`
  PASS: endpoint answers (any HTTP code — presence only, values out of
  scope). FAIL: connection refused/timeout (exporter or collector down —
  cite exit code, no fixes).
- Session count vs token burn heuristic: `opencode session list 2>&1 | head -20`
  alongside the tokenscope total from the first item.
  PASS: session count (< 15 per §3) proportionate to burn; no single
  runaway session dominates. FAIL: high burn with few sessions (runaway
  loop — cite session ID) or stale-session sprawl inflating cumulative
  burn (list IDs for cleanup follow-up).
  (History: tokenscope plugin dropped in 1yc6 Phase-2 at
  `home-manager/opencode.nix:168` — count-only, 0 hooks; re-add
  `@ramtinj95/opencode-tokenscope@1.8.1` iff `/tokenscope` is needed.
  Pattern source: ccusage / Manifest / ClawMetry.)

## Findings format (bd-ready rows)

`Title | file:line ref | severity` — severity uses bd priorities
(P0 critical … P4 backlog). Example:
`opencode-session-switch floats @latest | home-manager/opencode.nix:174 | P2`.
