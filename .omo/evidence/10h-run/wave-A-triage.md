# 10h autonomous run — Wave A triage notes (2026-09-20, owner-absent)

## Assumptions (assume-and-log, no confirmations per owner order)
1. No rebuilds: switch unit stale-failed (exit 4) + agent failed + load ~33 + FIDO gates. All fixes are tree-batched for the owner rebuild.
2. No secret values, no slot writes, no reboots, no physical QA, no session deletions (destructive).
3. Commits use explicit pathspecs; `.beads/issues.jsonl` never committed; push once at end.

## wjti (herdr 9 pending + stale switch) — triage 2026-09-20
- Live: herdr 0.8.2, 22 plugins enabled (matches issue: 22/31 Tier 0+1 live).
- nixpkgs-unstable tip now reports herdr **0.9.0** (mcp-nixos info); NixHub history still caps at 0.8.2 (2026-08-27).
  Our pin is rev 20b1ddd (2026-09-19). 0.9.0 likely landed within days of our pin — inclusion unverified
  (no eval under load 33). Next owner rebuild converges automatically either way; if 0.9.0 is in-pin,
  herdr-board/agent-quota/radar/herdr-projects unblock with zero extra work.
- Remaining pending (independent of 0.9.x): navigator, auto-title (spawn ENOENT in build), ttt (version
  detect), zoetrope (repeat build fail) need per-plugin diagnosis; crabbox needs host Crabbox first.
- Stale switch unit: STILL loaded/failed exit 4 (verified this session) — owner `reset-failed` or reboot
  gates every rebuild. Lane fix for rfad (logger PATH + journal-upload ordering) rides the same rebuild.
- Verdict: monitor-only. No tree edit from this lane. Confirm 0.9.0-in-pin at idle via
  `nix eval .#nixosConfigurations.stellar.config.environment.systemPackages` or post-switch `herdr --version`.

## 0tb (sops _meta 0/7) — triage 2026-09-20
- All 7 files lack `_meta_unencrypted` (grep -c = 0): secrets/{common,stellar,luna,saturn}.yaml,
  home-manager/secrets/{common,stellar,horizon}/secrets.yaml. Layout confirmed (dirs, not flat files).
- Adding meta requires decrypt+re-encrypt = owner-gated secret op (SOPS_AGE_KEY, owner types).
  Dormant luna/saturn/horizon may stay meta-free by owner scope decision.
- Verdict: owner-gated. No agent action. Resume recipe: owner runs sops-mcp `add_metadata` per live file
  (or scopes dormant out), commits, agent verifies with grep -c. Stays in_progress.

## 4stv (session hygiene) — triage 2026-09-20
- `session_list` shows 30 sessions (limit 30, likely more). Dominated by `Sisyphus - ultraworker`
  sessions from Sep-18..20; no `autotitle-temp` title visible in this listing (titles not shown by tool).
- Deletion is destructive + owner lane per issue AC. No deletions performed.
- Verdict: owner-gated. Resume recipe: owner reviews list, deletes junk/stale via TUI, confirms <15
  with meaningful titles. Stays in_progress.
