# Failover cluster — decision-complete plan 2026-09-20

Scope: ltf5, htpj, tvem, 7clq, 57n. RESEARCH+PLAN ONLY — this file and its
evidence companion are the sole deliverables; no source edits made.
Unrelated: `.omo/plans/tiered-test-vms.md` — untouched.

## STANDING ORDERS (hard constraints, restated — violations forbidden)

1. **oplire auto-reset is never denied, gated, or manual-approved.** The
   watchdog + daemon own the reset decision entirely (memory me475465b7b7d).
2. **Tier-0 pool separation stands.** NEVER fire (or propose firing) reset on
   TUI-only errors while the proxy probes 200 (oplire.nix:517-518, T13 PASS).
3. **No speculative `oplire-reset` as a user-facing fix for direct errors.**
   Rotation-capability stays UNDECIDED per incident (ltf5 correction); the
   NEXT-INCIDENT protocol decides, not new resets.
4. **Pool is a text-only fallback.** Proxy aliases tool names to Claude case,
   so agentic tool use through `oplire/*` breaks in the TUI (opencode.nix
   :42-45). Every failover step must state Q&A-vs-agentic explicitly; never
   present pool failover as lossless for agentic work until T2 proves it.
5. **Paid options permanently rejected** (w4p). 57n F5 is not re-proposed.

## Phase 0 — Stale-safe, agent-executable NOW (no rebuild, no switch unit)

| # | Task | Files | Verify |
|---|---|---|---|
| 0.1 | Backfill ltf5 protocol for Sep-19 21:14–22:31 window: watchdog tick outcomes + Device/egress from journals | read-only: `journalctl --user-unit oplire-quota-watch --since 2026-09-19`, `journalctl -u oplire-reset --since 2026-09-19` | evidence note under `.omo/evidence/10h-run/`; journals may already be rotated — time-boxed to 15 min, lapse if gone |
| 0.2 | F6 check: did opencode restart since F1 deploy? Determine whether ses_f449's chain-walk was runtime_fallback or manual; grep hook fire markers near 21:14 | read-only log scan | answers 7clq matcher question empirically |
| 0.3 | SDK session-update probe for htpj: can a plugin switch session model mid-run? (docs + local plugin SDK read, zero deploys) | read-only: installed oh-my-openagent bundle `dist/`, opencode docs | verdict note; decides plugin Phase 2 scope |
| 0.4 | Author T12 parity fix (`grep -a -E -q` → `grep -a -E -i -q` in `opencode-failover-run`) as UNCOMMITTED proposal or follow-up bead text only — NO edit per this task's MUST-NOT | — | proposal text ready for Phase 1 |
| 0.5 | 57n F7 cheap probes when quota healthy: `opencode export <dead-id>` on a poisoned session; `--fork` reasoning-block behavior | single CLI commands, headless-safe ids only | verdict note |

Acceptance Phase 0: 0.1–0.3 answered in evidence notes; 0.4 proposal text
exists; 0.5 run or explicitly deferred with reason.

## Phase 1 — Owner-gated: switch-unit reset + ONE rebuild batch

Prereq (owner, ~2 min): reset the stale transient so the agent path works
again, then `systemctl start nixos-rebuild-agent` as usual. ALL items below
are already fully specified; batch into a single rebuild:

| # | Task | Change | Acceptance |
|---|---|---|---|
| 1.1 | T12 parity fix | `home-manager/programs.nix:226` add `-i` flag | synthetic 18-row probe (T12 table) all-match parity |
| 1.2 | tvem re-pin (Option A minimum; B if owner picks) | `oh-my-openagent.jsonc` prometheus (or all four heavies) primary → `opencode/big-pickle` | headless A/B probe: `opencode run -m opencode/big-pickle` works; no gate error in 24h of headless legs |
| 1.3 | htpj plugin Phase 1 (toast + notify-send + watchdog-correlated log on limit signature; NO auto-switch) | NEW plugin source + wire-in (overlay pattern; upstream untouched) | `nix-instantiate --parse` OK; in-TUI manual trigger shows toast; zero Tier-0 interaction (notify path only, never reset path) |
| 1.4 | F6 opencode restart to activate F1 + 1.2 + 1.3 | owner-scheduled when no lanes fly | `agent=explore model=` log lines resolve; fallback fire observed on next 429 |

## Phase 2 — 7clq Track A+B (design → owner-gated probes)

- 2.1 T2: TUI-path tool_use acceptance through `oplire/*` (the core unknown).
  Owner-gated quota-spend probe: force direct 429 (controlled parallel burst
  per F2 discipline — max 2 lanes), attempt one agentic tool call via pool
  model in TUI, record verbatim. If tool-shape breaks: Track A verdict =
  Q&A-only pool, Track B failover becomes "park session on pool for Q&A +
  failback on recovery" instead of lossless agentic.
- 2.2 Failback-on-recovery design (currently undesigned): restore_primary
  exists in hook (cooldown 300s) for agent sessions; TUI failback is manual
  picker-switch-back today — specify whether plugin Phase 2 automates it.
- 2.3 htpj plugin Phase 2 (auto-switch) ONLY if 0.3 proves SDK model-switch
  AND 2.1 bounds the tool-shape risk (e.g. auto-switch Q&A turns, hold
  agentic turns with toast).

## Phase 3 — 57n closeout

- 3.1 F4 salvage runbook test (0.5 results) → docs; 3.2 F7 fork/prune
  verdicts → close or convert to build tasks; 3.3 close 57n when F6 done +
  F4/F7 recorded. F5 stays rejected (standing order 5).

## What runs while the switch unit stays stale-failed

- Everything in Phase 0 (read-only probes, doc reads, proposal text).
- Watchdog/daemon automation (already deployed generation) — unaffected.
- Manual workarounds: TUI picker → `oplire/*`; headless → bare
  `opencode-failover-run` WITHOUT `-m` (wrapper only retries no-model calls).
- NOTHING requiring rebuild: 1.1–1.3 code, tvem re-pin activation (config
  change needs rebuild+restart), plugin deploy.

## Suggested bd comment texts (DO NOT POST — drafts for owner approval)

- `ltf5`: "Cluster audit 2026-09-20: chain healthy (pool 200, ticks clean).
  Sep-19 21:14–22:31 ultraworker session hit both 429 and TUI-gate on
  spark-1.3; fallback chain walked to 1.2 then big-pickle. Propose backfill
  protocol from journals (Phase 0.1) or lapse. Evidence:
  .omo/evidence/10h-run/failover-cluster-2026-09-20.md"
- `htpj`: "Cluster audit 2026-09-20: proposal stands — plugin Phase 1
  (toast+notify, no auto-switch) batched into next owner rebuild; Phase 2
  pending SDK probe (Phase 0.3). Plan: .omo/plans/failover-cluster.md"
- `tvem`: "STILL OCCURRING — 34 real gate lines, latest Sep-19 22:31
  (ses_f449, spark-1.3 headless ultraworker). Chain survived via fallback
  walk, but spark-1.2 also 429'd 21:14. Recommend Option A minimum
  (prometheus→big-pickle) in next rebuild batch. Evidence + plan linked."
- `7clq`: "Wave evidence T1/T7/T10/T12/T13 all green; ses_f449 gives partial
  matcher answer (chain engaged across gate-containing session). Open: T2
  tool-shape probe (quota-spend, needs approval) + failback design. Plan:
  .omo/plans/failover-cluster.md Phase 2."
- `57n`: "Failure-mode→guard map refreshed (7 modes, see evidence). F6
  restart + F4/F7 probes outstanding; F5 confirmed not revisited. Propose
  Phase 3 closeout after next rebuild. No action until owner returns."
