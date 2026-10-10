# OpenCode Plugin Evaluation Harness

Trial each plugin one at a time. The global `~/.config/opencode/opencode.json`
is nix-managed (a symlink into /nix/store), so **do not edit it directly**.

## How to trial a plugin quickly

Option A — temporary project config (fastest, no rebuild):
Create `opencode.json` at a test-project root (or `/tmp/eval/opencode.json`)
and run opencode from there. Project config merges over global. Example:

    mkdir -p /tmp/eval && cd /tmp/eval
    cp eval/25-snip.json opencode.json
    opencode

Option B — flip the nix `settings.plugin` array and `home-manager switch`
(after we finalize which packages to keep).

Each file below is a complete native `opencode.json` containing exactly one
plugin (plus any required support files). Restart opencode after enabling.

## Files

| File | Package | Trial notes |
|------|---------|-------------|
| README.md | this file | |
| 01-snip.json | opencode-snip | NOT LIVE (absent from settings.plugin); trial-only, needs `snip` binary |
| 02-ignore.json | opencode-ignore | add a `.ignore` file |
| 03-token-monitor.json | opencode-token-monitor | RETIRED 2026-09-19: superseded by tokenscope (itself PARKED 1yc6 Phase-2, see below); trial history only |
| 04-tokenscope.json | @ramtinj95/opencode-tokenscope | PARKED 1yc6 Phase-2 (commented in settings.plugin, opencode.nix:168); trial history only — re-add if /tokenscope needed |
| 05-ascii.json | opencode-ascii | RETIRED 2026-09-19: plugin disabled per user request; trial history only |
| 06-unmoji.json | @bastiangx/opencode-unmoji | REMOVED Phase-1 (keyboard-lag bisect); trial history only |
| 07-autotitle.json | opencode-autotitle | PARKED 1yc6 Phase-2 (commented in settings.plugin, opencode.nix:172); trial history only |
| 08-handoff.json | opencode-handoff | joshuadavidthomas |
| 09-handoff-amp.json | @andrewhampton/opencode-handoff | pick ONE of 08/09 |
| 10-subtask2.json | @spoons-and-mirrors/subtask2 | PolyForm Noncommercial license |
| 11-morph.json | opencode-morph-fast-apply | needs MORPH_API_KEY |
| 12-plan-manager.json | opencode-plan-manager | needs plan-agent perms |
| 13-opentmux.json | opentmux | tmux integration; tmux present |
| 14-beads.json | opencode-beads | beads issue tracker; user already runs `bd` |

## Final decisions (wired into live config)

Approved plugins (currently in `settings.plugin` in `home-manager/opencode.nix`):
ignore, handoff (joshuadavidthomas), subtask2, plan-manager, opentmux, beads,
plus the pre-existing deps (direnv, log-sanitizer, session-switch,
oh-my-openagent stack). simple-notify was removed 2026-10-10 (owner asked
for no desktop notifications; TUI `attention` is off too). Parked/dropped, trial history only:
tokenscope, autotitle (1yc6 Phase-2); unmoji, superpowers (Phase-1); ascii
(per user request); token-monitor (superseded); snip (not in settings.plugin).

Not in `settings.plugin` (source-loaded / not npm-fetchable, parked as follow-up:
- `opencode-morph-fast-apply` — not published on npm; loads from repo source;
  additionally requires a PAID `MORPH_API_KEY` to function.
- `opencode-context-analysis-plugin` — not published on npm.
- Andrewhampton `opencode-handoff` — CONFLICTS with joshuadavidthomas's
  `opencode-handoff` (both define `/handoff` + `read_session`). Only one kept.

MCP candidates researched, not added by default:
- `AlaeddineMessadi/opencode-mcp` — lets OTHER MCP clients drive opencode;
  marginal when you already run opencode itself.
- `nosolosoft/opencode-mcp` — too immature (6 tools).

## Keyboard-lag bisect (in progress)

Root cause: opencode runs all plugin hooks serially with NO timeout
(plugin/index.ts:291-294). 17 plugins caused TUI typing lag (doubled chars).
The prior "tuning" keys were NOT valid opencode keys (silently ignored),
so they were removed: settings.performance{max_concurrent_plugins,
plugin_timeout,input_debounce} and tui.keybinds{disable_key_repeat_delay,
debounce_input}.

Phase 1 (done): removed superpowers, opentmux, unmoji.
Kept beads. Rebuild via `sudo nixos-rebuild switch --flake /home/inti/my-little-flake`
(home-manager is a NixOS module here; NO standalone home-manager switch).
Phase 2 (executed in source, 1yc6): ascii/token-monitor already absent;
tokenscope (0 hooks, count-only) and autotitle (message.part.updated +
session.idle, hot-path) commented in opencode.nix. Live count 20 → 18 in
source; takes effect on next rebuild. If lag still persists after that,
next tier: notify/ntfy.sh/quota/direnv/agentdeals, then re-add innocent ones
(tokenscope first if /tokenscope is needed).
