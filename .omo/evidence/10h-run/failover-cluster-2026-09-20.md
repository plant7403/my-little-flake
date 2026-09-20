# Failover cluster — consolidated status 2026-09-20

RESEARCH ONLY. Zero source edits, no rebuild, no bd writes, no resets fired.
Branch dev @ e831bb74. Switch unit `nixos-rebuild-switch-to-configuration` is
LoadState=loaded/ActiveState=failed (stale transient re-armed) — all `.nix`
deploys owner-gated until owner runs `sudo -n systemctl reset-failed`-class
reset (only `start nixos-rebuild-agent` is NOPASSWD; stop/reset denied).

## Live state at audit time (2026-09-20 ~07:35 UTC)

- Pool `:8080/v1/models` 200, 7 ids (big-pickle, ling-3.0-flash-fin-free,
  mimo-v2.5-free, spark-1.2/1.3-contributor-free, nemotron-3-ultra-free,
  nemotron-3.5-lightning-free). POOL HEALTHY.
- `:3000/v1/models` returns web-UI HTML, not JSON — expected (Zen gateway API
  is not that path; NOT a fault signal).
- Watchdog ticks 07:18/07:24/07:28/07:34 all `tui_errors=0 tui_poison=0
  proxy_http=200 giveup=0 / cycle done`. No incident in progress.
- TUI log 87.5 MB; tvem-gate string appears 51x raw, **34x real** (excl.
  `evaluated permission=` self-echoes — the known ltf5 self-count trap).

## Per-issue status

### ltf5 — Direct-model auto-recover (open, P1, feature)

- Known: Oracle NOT-FEASIBLE verdict (WARP can't fix account-bound quota) was
  RETRACTED same day (memory mc953e81a9875). Standing rule now: quota basis
  account-vs-IP is UNDECIDED per incident; 200-vs-429 simultaneity proves
  nothing (separate buckets). Tier-0 stands as identity-burn policy, NOT a
  feasibility verdict. NEXT-INCIDENT protocol on issue: record time+text, tick
  outcome, compare post-reset Device/egress vs 07:05 baseline, check whether
  the SAME direct model recovers after rotation.
- Known: 06:38 Tier-1 + 06:44 Tier-2 fired automatically Sep-19; pool 200
  since ~07:05. Chain works.
- Open: has any direct-limit incident occurred SINCE the 07:05 baseline to run
  the protocol against? (Yes — see tvem below, Sep-19 21:14–22:31. Protocol
  fields — tick outcome at that window, Device/egress delta — were NOT
  recorded. First open task: backfill from journals while they exist.)

### htpj — TUI auto-failover to pool (in_progress, P2, feature)

- Known: config-level failover does NOT exist (schema walk HITS: NONE, memory
  mabf464166848). Only viable path is a local plugin (session.error +
  tui.toast.show + SDK client). Auto-switch mid-run UNPROVEN — needs SDK
  session-update probe.
- Open: SDK probe result; whether plugin toast/notify alone (no auto-switch)
  is acceptable as Phase 1; greenlight to write plugin source (awaiting since
  Sep-19).

### tvem — Headless TUI-gate (open, P1, bug) — STILL OCCURRING

- Known: root-cause verdict `.omo/evidence/tvem/verdict.md` — spark-1.3 is
  not headless-usable here (gateway TUI-context gate; auth.json empty).
  Fix options A (re-pin prometheus→big-pickle) / B (all four heavies) / C
  (hold for htpj). Awaiting owner greenlight since Sep-19.
- NEW (this audit): gate STILL fires. Session ses_f44946230ffe6y0Q28IRlS0iKj
  (Sisyphus ultraworker, Sep-19 21:14–22:31) hit BOTH classes on spark-1.3
  primary: `Rate limit exceeded` x4 AND `free tier can only be used from
  within OpenCode` x2. Model mix in that session: spark-1.3 (6),
  spark-1.2 (1), big-pickle (2) — i.e. runtime_fallback DID walk the chain
  (1.3→1.2→big-pickle) and the session continued. Workaround chain holds,
  but note the 21:14 lines show spark-1.2 ALSO 429'd — chain survived only
  because big-pickle or pool absorbed it.
- Open (probe-gated): does the session survive END-TO-END on pool for agentic
  work, or only Q&A (tool-shape limit)? T10 says headless `opencode run -m
  oplire/...` hangs identically to direct control — inconclusive, pool not
  indicted. Whether `oplire/*` picker-pool manual workaround still holds in
  TUI: not re-probed this audit (quota-healthy now; T1 PONG from Sep-19
  stands as last proof).

### 7clq — Lossless pool failover epic (in_progress, P1, epic)

- Known: wave plan delivered (15 tasks); evidence T1 (pool PONG 200),
  T7 (trigger contract 8 rows), T10 (registry resolves pool ids; headless-run
  hang is box limitation, not pool defect), T12 (case-drift: wrapper
  case-sensitive vs watchdog `-i`), T13 (Tier-0 invariance PASS, PROCEED
  gate). runtime_fallback already armed in oh-my-openagent.jsonc (57n F1).
- Known: T7/T8 caveat — tvem gate string may not match the hook's
  status-code matcher. PARTIALLY ANSWERED tonight: ses_f449 shows the
  fallback chain DID engage across a session containing gate errors — but
  indistinguishable whether it fired on the 429 lines, the gate lines, or
  both. Matcher-vs-gate-string remains formally open.
- Open: T2 (TUI-path tool_use acceptance through pool — the core Track A
  question); failback-on-recovery design (Track B second half, undesigned).

### 57n — Session survivability (in_progress, P1, feature)

- Known: design doc `.omo/evidence/survivability/design-2026-09-14.md` +
  F1/F2/F3 implemented (commits 6f16ed3f, 5b288c10, fd1d705b); F6 restart
  owner-gated; F5/F7 out of scope. F4 salvage runbook docs-only, untested.
- Failure-mode → guard map (current):
  1. Direct 429 → runtime_fallback (F1 armed; F6 restart pending to take
     effect) + failover-run wrapper (headless, no `-m` only) + Tier-0 notify.
  2. tvem gate on headless spark-1.3 → wrapper LIMIT_RE covers string;
     watchdog tui_new covers it; hook numeric [429,500,502,503,504] may NOT
     match a non-429 gate error (open — see 7clq matcher question). Config
     re-pin (Option A/B) is the structural fix, owner-gated.
  3. Fallback-model 429 (spark-1.2 429'd Sep-19 21:14) → chain ends at
     oplire/big-pickle text-only; agentic survival past that point is
     Q&A-only (planned: htpj/7clq-Track B).
  4. encrypted_content poisoning → reasoningSummary=null hardening
     (opencode.nix:36-40) + watchdog tui_poison notify + F4 salvage;
     planned F7 fork/export probes, unrun.
  5. server_error / not-valid-JSON → hook numeric 500/502/503/504 +
     watchdog poison scan covers "not valid JSON".
  6. Pool-down (probe non-200) → Tier-1 reconnect + Tier-2 reset, automatic.
  7. Stale switch unit → NO guard; every .nix deploy blocked until owner
     reset. All deploy work queues behind it.

## Open questions (owner decisions)

1. tvem A vs B vs C (re-pin scope)? Ses_f449 evidence strengthens A-minimum
   (prometheus=planner builder keeps dying headless); B costs the spark-1.3
   reasoning tier design intent.
2. htpj greenlight: plugin build (toast+notify Phase 1, auto-switch Phase 2
   pending SDK probe)?
3. ltf5 protocol backfill: worth journal-diving Sep-19 21:14–22:31 window
   for tick outcomes + Device/egress, or let it lapse and run protocol on
   next incident?
4. 7clq T2 owner-gated probe: force a direct 429 (parallel burst) to test
   TUI-path tool_use through pool — spends quota deliberately; approve?
5. 57n F5 (paid fallback) stays rejected per standing rule — confirm no
   revisit (w4p stays closed)?
