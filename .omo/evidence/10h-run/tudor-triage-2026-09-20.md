# Tudor triage — 2026-09-20 (read-only, covers wdk + xz3w + 5ux)

Scope: read-only log triage. No units touched, no rebuild, no enroll/verify attempted,
no secrets read, no bd updates posted. Baseline: `.omo/evidence/10h-run/tudor-diagnosis-2026-09-15.md`
(Lane J) + `.omo/evidence/hardware/5ux-deep-2026-09-14.md` + bd notes on wdk/xz3w/5ux (read via `bd show`).

## 0. Journal-retention caveat (read this first)

- `journalctl --list-boots` retains only: Sep 17 06:18 → Sep 20 07:23 (+ one Mar stub).
  All Sep 14–16 entries (Lane J's 17-volley day, Sep-15 dumps, sleep cycles) have aged out.
- Every "--since Sep-06 / 14d" count below is effectively a **~3d window (Sep 17–20)**.
  Cross-window comparisons with Lane J counts are rotation-skewed, flagged inline.

## 1. Live unit + device state (read-only)

```
fprintd.service:               ActiveState=active / SubState=running / NRestarts=0
tudor-host-launcher.service:   ActiveState=active / SubState=running / NRestarts=0
lsusb -d 06cb::                Bus 003 Device 003: ID 06cb:00be Synaptics, Inc.
dmesg:                         Operation not permitted (agent context) — bhy -71 cross-check
                               impossible here; journald used instead. No usb -71 lines surfaced
                               via journalctl -k grep in the retained window.
```

Launcher PID 4105 alive since Sep 19 17:35 (long-lived; dumps below are child `tudor_host`
PIDs 4174/5851/3966/51456, launcher survives them).

## 2. Overheat-disabled volleys TODAY: 9 lines, all Sep 20 (retained-window total = 9)

```
sep 20 07:07:09  tudor_host_launcher[4105]: [ERR] Error starting capture: 0x800703e3!
sep 20 07:07:09–11  fprintd[70589]: Device disabled to prevent overheating. ×4 (volley 1)
sep 20 07:10:13     fprintd[70589]: Device disabled to prevent overheating. ×1 (stray)
sep 20 07:16:02     tudor_host_launcher[4105]: [ERR] Error starting capture: 0x800703e3!
sep 20 07:16:02–04  fprintd[70589]: Device disabled to prevent overheating. ×4 (volley 2)
```

Zero overheat lines Sep 17–19 in the retained journal. Classic fixed-shape 4-line volleys,
each opened by a `0x800703e3` capture error (same shape as Lane J).

## 3. xz3w causal model CONFIRMED again, 1:1, twice today

Noctalia fingerprint claim/release vs overheat lines (same journal, seconds precision):

| noctalia event | overheat consequence | delta |
|---|---|---|
| 07:03:12 claimed | 07:07:09 volley 1 (×4) | +4 min |
| 07:10:09 released | 07:10:13 stray (×1) | +4 s |
| 07:13:26 claimed | 07:16:02 volley 2 (×4) | +~3 min |

Sep-19 pairs fit the same model: claim 17:52:58 → `0x800703e3` 17:55:59 (+3 min);
claim 19:01:24 → `0x800703e3` 19:01:28 (+4 s), released same second.
This is the third independent day showing claim→heat→disable coupling (Sep 17 session
proof on xz3w, Sep 19, Sep 20). Heat source = sustained claimed-hold polling, not ambient.

## 4. Teardown signature persists post synatudor-03-15 (5ux)

- `0x800703e3` count (retained ~3d window): **52**.
- `tudor_host` coredumps (retained window): **4** —
  Sep 17 06:19:17 (pid 4174), Sep 17 09:21:55 (pid 5851),
  Sep 18 15:34:15 (pid 3966), Sep 18 21:27:09 (pid 51456).
- `pthread_mutex_lock(&obj->evtqueue_lock) failed: 22 [Invalid argument]`: **4** —
  Sep 17 09:21:47 (→ dump +8 s), Sep 18 15:34:11 (→ dump +4 s),
  Sep 18 21:27:06 (→ dump +3 s), **Sep 19 11:33:48 (NO retained dump after)**.
- Sep-19 11:33:48 context: `LIBUSB_TRANSFER_NO_DEVICE` → `Closed tudor device` →
  EINVAL, and no `dumped core` line anywhere after in the retained journal.
  First observed EINVAL-without-dump: either the 03-15 graceful-retry path finally
  absorbed one instance, or the dump line was lost to rotation. Single datapoint —
  watch, do not claim the teardown bug fixed.
- Sep 17 06:19:17 dump has no retained preceding EINVAL (line likely aged/rotated
  out of its boot journal, or a variant signature).
- fprintd `suspend.h` / `close_sleep_inhibitor` / SIGABRT lines in retained window: **0**.
- Sleep cycles in retained window: **0** (`hybrid-sleep requested|Reached target Sleep|
  returned from sleep` all empty) — suspend-adjacency untestable this window; the two
  Lane-J same-second proofs stand unrefuted.

## 5. Verdict

- **Root-cause hypothesis (unchanged, strengthened):** (1) PRIMARY stays the
  driver/firmware teardown bug — EINVAL-on-evtqueue_lock still precedes dumps within
  seconds, 4 new dumps Sep 17–18, `0x800703e3` still flowing (52/3d). synatudor-03-15
  did not end the cluster. (2) Noctalia long-hold claims confirmed as the overheat
  heat source — three days of 1:1 claim→volley coupling, including a release→stray
  +4 s pair today. (3) Suspend remains amplifier-only (no new data either way).
- **Proposed fix direction:** xz3w owner decision (KEEP lockscreen fingerprint +
  resumeCommands restart, gen xafkmxyg live) holds; next step is claim-policy work
  (shorten/noctalia hold behavior on lock screen) since today's data proves the claim
  is the heat source. wdk acceptance (7d clean: no volleys + no dumps) is UNMET —
  volleys fired today. 5ux acceptance (reliable capture, no 0x800703e3, no dumps / 7d)
  is UNMET — 52 errors + 4 dumps in window.
- **Owner-gated: YES.** Everything downstream needs the owner: finger-press verify
  after cooldown (xz3w pending), any claim-policy or retry-storm config change needs a
  rebuild through the (currently stale, owner-gated) switch path. Agent applied nothing.

## 6. Suggested bd comment text (DO NOT POST — owner/agent-lead to paste)

- wdk: `2026-09-20 read-only triage (.omo/evidence/10h-run/tudor-triage-2026-09-20.md): 9 overheat lines today (volleys 07:07 ×4 + 07:16 ×4, stray 07:10 ×1). 7d-clean acceptance UNMET. Journal retains only Sep 17+ (Sep 14–16 aged out), so counts are ~3d-window. WATCH-CONTINUES.`
- xz3w: `2026-09-20 read-only triage: claim→overheat coupling confirmed 1:1 twice more — claim 07:03:12 → volley 07:07:09; release 07:10:09 → stray 07:10:13 (+4s); claim 07:13:26 → volley 07:16:02. Heat source = claimed-hold polling (3rd confirming day). Next: claim-policy step; finger-press verify after cooldown still pending (owner).`
- 5ux: `2026-09-20 read-only triage: teardown signature persists post-03-15 — 4 tudor_host dumps (Sep 17 ×2, Sep 18 ×2), EINVAL→dump within 4–8 s in 3/4 cases, 52× 0x800703e3 in retained ~3d window. One EINVAL (Sep 19 11:33:48) with no retained dump — watch item, not a fix claim. Acceptance UNMET.`

## 7. Commands executed (all read-only)

```
journalctl -b --no-pager | grep -Ei 'tudor|fprintd|overheat|disabled' | tail -n 60
journalctl -b --no-pager | grep -Ei 'tudor_host|fprintd|overheat|0x800703e3|LIBUSB|evtqueue' | tail -n 60
systemctl show fprintd.service tudor-host-launcher.service -p Id,ActiveState,SubState,NRestarts
systemctl is-active fprintd.service tudor-host-launcher.service
lsusb | grep -Ei 'yubico|synaptics|06cb'; lsusb -d 06cb:
dmesg | tail -n 40 (denied: Operation not permitted); dmesg | grep -Ei 'error -71|urb status -71' (denied)
journalctl --since 2026-09-20/2026-09-06 --no-pager | grep -c 'Device disabled to prevent overheating' (9 / 9)
journalctl --since 2026-09-06 | grep -cE 'tudor_host.*dumped core' (4) + tail; grep -c 'pthread_mutex_lock.*evtqueue_lock' (4) + timestamps
journalctl --since 2026-09-06 | grep -c '0x800703e3' (52)
journalctl --since 2026-09-06 | grep -Ei 'hybrid-sleep requested|Reached target Sleep|returned from sleep' (empty)
journalctl --since 2026-09-06 | grep -Ei 'suspend.h|close_sleep_inhibitor|fprintd.*SIGABRT|fprintd.*dumped core' (empty)
journalctl --since 2026-09-17 --until 2026-09-17 / --since 2026-09-18 dump-context windows; --since 2026-09-19 11:33 --until 11:40 EINVAL window
journalctl --since 2026-09-19 | grep -Ei 'noctalia.*fingerprint|fingerprint.*claim' (claim/release timeline)
journalctl --list-boots; journalctl --disk-usage (105.6M)
bd show my-little-flake-wdk/xz3w/5ux --json (read-only context)
```
