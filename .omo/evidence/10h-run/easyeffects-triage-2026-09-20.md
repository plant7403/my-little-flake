# EasyEffects triage — 2026-09-20 (read-only, covers dd2 + eje)

Scope: read-only log triage. No units touched, no config edits, no restarts, no secrets,
no bd updates posted. Baseline: `.omo/evidence/10h-run/eje-diagnosis-2026-09-15.md` +
`lock-easyeffects-2026-09-15.md` + `.omo/evidence/eje-escalation-2026-09-15.md` +
bd notes on dd2/eje (read via `bd show`).

## 0. Journal-retention caveat

`journalctl --list-boots` retains only Sep 17 06:18 → Sep 20 07:23. All "--since Sep-06 /
14d" counts below are effectively a **~3d window (Sep 17–20)**.

## 1. Kill census: storm RESUMED after two quiet days

`easyeffects.service: Main process exited, code=killed, status=9/KILL` per day:

| day | kills |
|---|---|
| Sep 17 | 0 |
| Sep 18 | 0 |
| Sep 19 | 9 |
| Sep 20 | 84 |
| retained-window total | **93** |

- Fresh loop started **Sep 20 03:22:55** (restart counter reset to 1 → quiet before),
  ~14–19 s cadence (kill → `Scheduled restart` → `Started EasyEffects` → kill),
  counter reached **85** by 04:19:02. Sample tail:
  `03:39:39 killed (counter 83→84) … 04:19:02 Started (counter 85)`.
- Current unit state (read-only): `ActiveState=active / SubState=running / Result=success /
  NRestarts=85 / MemoryMax=infinity / WatchdogUSec=0`. Still looping as of observation.
- Per-cycle peaks in the tail window (~123–279M class, e.g. 142.1M at 03:39:39) —
  not size-driven, same as all prior bursts.

## 2. NEW: first-ever easyeffects coredump — SIGSEGV, not SIGKILL

```
sep 20 04:17:36 easyeffects[2441980]: PageStreamsEffects.qml:27:1: QML PageStreamsEffects:
                                     Created graphical object was not placed in the graphics scene.
sep 20 04:18:56 systemd-coredump[2538756]: Process 2441980 (.easyeffects-wr) of user 1000 dumped core.
sep 20 04:18:57 easyeffects.service: Main process exited, code=dumped, status=11/SEGV
sep 20 04:18:57 easyeffects.service: Consumed 13min 28s CPU over 39min wall, 509M peak, 134.6M swap.
sep 20 04:18:57 kdeconnectd[6760]: No object for name "easyeffects_source"
```

- `coredumpctl`-equivalent via journal: exactly 1 easyeffects dump in retained window
  (prior 14d finding "No coredumps found" still held through Sep 15 — this is new).
- Preceded by the standard wedge markers on the same PID: PipeWire `unknown resource
  39/40/41 op:2` remote errors 03:45:01 + DeepFilter underruns (RTF 1–8) from fresh
  start. So the wedge now has TWO observed outcomes: external SIGKILL (loop) and an
  internal SEGV (GUI/QML-adjacent stack frames in the dump header listing).
- PipeWire churn again today: `unknown resource 47/48/49 op:2` burst 07:03:05 on the
  post-SEGV process, `easyeffects_source` node-loss after every kill (kdeconnectd).

## 3. OOM exclusion still holds (quadruple)

- `journalctl -k --since Sep-06 | grep -ci 'out of memory|killed process|oom-killer'` = **0**.
- `/sys/fs/cgroup/user.slice{,/user-1000.slice}/memory.events`: `oom_kill 0` both.
- Unit: `MemoryMax=infinity`, `WatchdogUSec=0` (watchdog/cgroup-limit ruled out again).
- earlyoom: zero action lines anywhere near the kills (03:38–03:39 window shows kills
  only, no earlyoom lines at all). No `Stopping` lines before kills (stop-escalation out).
- Killer sender remains journal-silent same-UID SIGKILL — UNKNOWN, unchanged.

## 4. DSP-overload wedge: still live, still undeclared

- `Underrun detected` count since Sep 17: **116**, RTF 1–8 (`Processing too slow!`),
  firing within seconds of fresh restarts (e.g. 04:19:21 ×5 on the post-SEGV process).
- Repo config (read-only grep, `home-manager/desktop/easyeffects.nix`):
  declared preset = `light`; `light.json` contains output-chain only (no input DSP).
  `Masc-NPR-Voice-and-Noise.json` stacks **`rnnoise#0` (bypass=False, ACTIVE)** +
  **`deepfilternet#0` (bypass=True)**.
- dd2's repo fix **already landed in-tree**: `f05d87f9 fix(easyeffects): bypass
  DeepFilterNet to stop SIGKILL loop` (after `bde2bc09` externalization).
- But the LIVE process still logs `deep_filter_ladspa` underruns today ⇒ runtime
  preset ≠ declared/repo preset (in-app state DB at `~/.config/easyeffects/`, or
  user-switched in-app to Masc-heavy), same discrepancy as Sep 15. The repo fix has
  NOT reached the runtime: either no rebuild/switch deployed it (host saturated,
  switch path stale/owner-gated), or HM preset delivery doesn't override live state.
  Either way the DSP overload mechanism (H1′) is unmitigated in the running process.

## 5. Verdict

- **Root-cause hypothesis:** unchanged class, escalated severity —
  audio-graph-churn wedge (DeepFilter RT overload with stacked RNNoise in the runtime
  chain, PipeWire remote-error precursors) + external journal-silent same-UID SIGKILL
  sender (still unknown). NEW second failure mode: internal SIGSEGV (first coredump,
  QML-adjacent) — the wedge can now crash the process by itself, not just invite a kill.
  dd2's "stacked RNNoise+DeepFilterNet exceeds realtime budget" is corroborated live
  (116 underruns, RTF ~1).
- **Proposed fix direction (cheapest first, all unapplied):**
  1. Runtime preset reconciliation — point the LIVE app at `light` / disable the
     input-chain NN plugins in-app (owner GUI action, no rebuild needed); verify with
     `journalctl --user -u easyeffects --since '1 hour ago' | grep -c Underrun` → expect 0.
  2. Deploy `f05d87f9` via rebuild-agent switch (owner-gated; also answers whether HM
     preset delivery overrides live state — re-count underruns post-switch).
  3. Killer identification: owner shell-history check around Sep 20 03:22–03:40 and
     Sep 19 kills (`grep -rE '(kill|pkill|killall).*easyeffects' ~/.*history*`); if empty,
     audit session helpers/timers (`systemctl --user list-timers`).
  4. Loop breaker: StartLimit/restart-cap in the user unit via nix (owner-gated change).
  5. If SEGV recurs post-wedge-fix, attach that coredump (`coredumpctl info`) as its own
     upstream-leaning thread — different signature from the SIGKILL loop.
- **Owner-gated: PARTIALLY.** (1) is an owner GUI click, no agent action possible;
  (2)/(4) need the rebuild path (host load ~33 + stale switch unit = owner-gated);
  (3) is owner-only (shell history). eje acceptance (killer named + recurrence stopped
  or benign-with-rate + state matches intent) is UNMET — 93 kills/3d is a resumed storm,
  not benign. dd2 fix is in-tree but not live.

## 6. Suggested bd comment text (DO NOT POST — owner/agent-lead to paste)

- eje: `2026-09-20 read-only triage (.omo/evidence/10h-run/easyeffects-triage-2026-09-20.md): storm RESUMED — 0 kills Sep 17–18, 9 Sep 19, 84 Sep 20 (93 retained-window; counter hit 85). Fresh loop from 03:22:55. OOM exclusion re-held (kernel 0, cgroup oom_kill 0, earlyoom silent). Killer still UNKNOWN. Acceptance UNMET.`
- dd2: `2026-09-20 read-only triage: repo fix f05d87f9 (deepfilternet bypass) is in-tree but NOT live — process still logs deep_filter underruns (116 since Sep 17, RTF 1–8); runtime preset ≠ declared light (Masc stack rnnoise ACTIVE + deepfilter running per logs). NEW: first easyeffects SIGSEGV coredump Sep 20 04:18:56 (QML-adjacent, 509M peak) — second failure mode, watch. Next: owner in-app preset switch to light (no rebuild) + deploy f05d87f9 via rebuild when ungated.`

## 7. Commands executed (all read-only)

```
journalctl --since '2026-09-06' --no-pager | grep -Ei 'easyeffects|SIGKILL|oom-killer|out of memory|pipewire.*(error|underrun|xrun)|deep_filter.*Underrun' | tail -n 60
journalctl --since Sep-06 | grep -c 'easyeffects.service: Main process exited, code=killed' (93)
journalctl --since Sep-06 | grep -Ei 'easyeffects.*dumped core|easyeffects.*status=11' (1 SEGV)
journalctl -k --since Sep-06 | grep -Eic 'out of memory|killed process|oom-killer' (0)
systemctl --user show easyeffects.service -p ActiveState,SubState,NRestarts,Result,MemoryMax,WatchdogUSec
cat /sys/fs/cgroup/user.slice/memory.events + /sys/fs/cgroup/user.slice/user-1000.slice/memory.events | grep -i oom (all 0)
journalctl --since 2026-09-20/03:38 --until 2026-09-20/03:42 | grep -Ei 'earlyoom|easyeffects.*kill|oom' (kills only)
per-day kill loop for 2026-09-17..20 (0/0/9/84); Underrun count since Sep-17 (116)
journalctl --since 2026-09-20/00:00 --until 2026-09-20/03:40 | grep -E 'easyeffects.service: (Main process exited|Scheduled restart|Started)' | head (storm onset 03:22:55)
journalctl --since 2026-09-20/04:17 --until 2026-09-20/04:19 | grep -A14 'dumped core' (SEGV header)
grep -l -Ei 'deepfilter|rnnoise' home-manager/desktop/easyeffects/presets/*.json (Masc only)
python3 json reads: light.json keys (output-only); Masc deepfilternet#0 bypass=True, rnnoise#0 bypass=False
git --no-pager log --oneline -3 -- Masc-NPR-Voice-and-Noise.json (f05d87f9 on top)
bd show my-little-flake-dd2/eje --json (read-only context)
```
