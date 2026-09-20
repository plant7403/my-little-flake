# UI/terminal bug cluster triage — 2026-09-20 (read-only)

Branch: dev. Host load high, rebuild in flight — no evals, no restarts, no service touches.
Baseline read first: `.omo/plans/ghostty-close-freeze.md` (not duplicated below, only live-state deltas).
All five beads issues stay `in_progress`. No bd posts made; suggested comment texts banked per issue.

## Live versions + flake pins (2026-09-20)

- Ghostty 1.3.1 (`ghostty --version`), GTK/OpenGL Wayland per jfo forensics.
- Niri 26.04 (Nixpkgs) (`niri --version`).
- Zed 1.18.0 (`zed --version`).
- Noctalia flake pin: rev `170845e62c03f4a07cb4ae47d1d8d1a9435b5ff9` (flake.lock `noctalia`).
- Niri via `github:epireyn/niri-flake` (flake.nix:37-38); `niri-stable` follows upstream niri-wm/niri.
- Zed ships from nixpkgs (no version pin in flake); theme owned by stylix, transparency via `experimental.theme_overrides` in `home-manager/zed/default.nix`.

## Bounded journal signal (last 24h, user unit, err priority, grep ghostty|niri|zed|noctalia|i915|drm)

- Zero ghostty/niri/zed/noctalia coredumps or hang language.
- Zero i915/DRM errors.
- Only crash in window: `systemd-coredump: Process 2441980 (.easyeffects-wr) dumped core` (Sep 20 04:18, audio worker, unrelated to this cluster; see `easyeffects-triage-2026-09-20.md` if present).
- Benign repeat: `dbus-broker-launch: Ignoring duplicate name 'com.mitchellh.ghostty'` x4 across Sep 19–20 (dual activation of the ghostty dbus service file; cosmetic, not a freeze signal).

## Per-issue triage

### jfo — ghostty close-deadlock (1.3.1, Niri/Wayland)

- Observed signal: no recurrence evidence in 24h err journal; mitigations from plan verified live in tree — `gtk-single-instance = "false"` (ghostty.nix:42), `alpha-blending = "linear"` (ghostty.nix:61). Plan todos 1–5 + F1–F4 all checked.
- Hypothesis (unchanged): upstream ghostty #13091 main→join(io)→join(io-reader)→futex park; shared-process accepted by owner so recurrence remains possible.
- Fix direction: none available in-tree; gdb capture runbook already banked in bd notes for next freeze.
- Owner-gated vs agent-executable: owner-gated (1-min two-window close repro + next-freeze gdb capture). Nothing agent-executable remains.
- Suggested bd comment (do NOT post): `Triage 2026-09-20: 24h err journal clean (no ghostty/niri coredump or hang language); mitigations live (single-instance=false, alpha-blending linear). No recurrence to capture. Next step is owner-side: two-window close repro or gdb runbook on next freeze.`

### 7vu — ghost terminal freezes intermittently

- Observed signal: same clean 24h journal as jfo; GPU-stall mitigation live (`alpha-blending linear`, blur hardened per plan). Note discrepancy in records: jfo description frames 7vu as GPU-compositing stall (mitigated), while 7vu description frames it as opencode serial plugin-hook stall / herdr pane stall. Both hypotheses still open; neither confirmed.
- Hypothesis: (a) GPU-compositing stall (mitigated, watching) vs (b) opencode serial hooks with no timeout (plugin/index.ts:291-294) stalling TUI input; ignored nonstandard `tui.keybinds.disable_key_repeat_delay`/`debounce_input` keys give no relief.
- Fix direction: needs repro with cursor-vs-input distinguisher (recipe banked Sep-15) to separate GPU stall from TUI-input stall before any edit.
- Owner-gated vs agent-executable: owner-gated (live freeze observation + distinguisher). No config edit justified on current signal.
- Suggested bd comment (do NOT post): `Triage 2026-09-20: 24h journal clean; GPU mitigations live. Two hypotheses still open (GPU stall vs opencode serial-hook stall) — needs cursor-vs-input distinguisher at next live freeze before any edit.`

### ab2 — screen flickers sometimes

- Observed signal: zero i915/DRM errors in 24h; Sep-15 lane already logged NO-SIGNAL in 7d (only boot-probe + sleep-resume i915 lines, one self-recovered atomic-update failure).
- Key delta: the VRR-off experiment has LANDED — `home-manager/niri.nix:56,68,78` all `variable-refresh-rate = false`, via commit `481b19e4 niri: cut compositing cost for under-load FPS (VRR off, xray blur, 2-pass)`. The prime suspect (VRR on eDP-1) is therefore already removed in tree.
- Hypothesis: if flicker persists post-481b19e4, VRR is eliminated and suspicion moves to blur/compositing cost under load or panel-level (PSR) behavior.
- Fix direction: no further agent edit; needs owner eyeball watch confirming flicker gone/still-present on the current generation.
- Owner-gated vs agent-executable: owner-gated (multi-day eyeball watch). Agent-executable follow-up only if owner reports persistence (then: PSR/kernel-param lane).
- Suggested bd comment (do NOT post): `Triage 2026-09-20: VRR-off experiment already landed (481b19e4, variable-refresh-rate=false on all outputs); 24h journal has zero i915/DRM errors. If flicker is gone this likely closed it — please confirm by eyeball watch, else report timestamp of next flicker for journal pairing.`

### gw0 — Zed text desaturated after metheme switch

- Observed signal: config read shows REGRESSION RISK. The Sep-14 opaque fix (editor+gutter opaque `#27292eff`, explicit selection/surface/terminal.fg) was followed by the gw5 transparency ladder: `6122bbb3 zed gw5 balanced transparent+styled`, `f769e2c0 styled regions on alpha ladder`, `b8775e23 almost-transparent stacking-aware alphas`, `76f42b8e strong metheme-only transparency`. Live tree now has translucent anchors again (e.g. `background #17191e1a`, `element.background #32363d26`, editor anchor `#27292e33` per file header comment) — the exact bleed-through mechanism (translucent editor bg over blurred wallpaper washing out `#EAF2FF` glyphs) may be reintroduced.
- Hypothesis: desaturation returns iff editor/gutter layers are translucent over the niri all-window blur + wallpaper; gw5 re-opened that path.
- Fix direction (agent-executable, but needs owner visual confirm first): re-opaque editor+gutter to metheme base00 while keeping chrome translucency (repeat of the proven Sep-14 recipe), or tune gw5 ladder alphas up for text layers only.
- Owner-gated vs agent-executable: owner-gated first (30s visual confirm: crisp light-on-dark-slate text? drag-select visible? terminal readable? popup legible?). If confirmed bad → agent-executable follow-up edit.
- Suggested bd comment (do NOT post): `Triage 2026-09-20 (read-only): gw5 ladder (6122bbb3 + follow-ups) re-introduced translucent editor/gutter layers after the Sep-14 opaque fix — desaturation mechanism may be back. Please run the 30s visual check (code text crispness, drag-select, terminal, popup); if washed out, the fix is re-opaque editor+gutter, agent-executable on your go.`

### 6em — Noctalia time widget click opens first tab of same menu

- Observed signal: fixed in tree AND live config path verified — `home-manager/config/settings.toml:1237-1238` holds `[widget.clock.actions] left = "panel-toggle control-center home"` (control-center home = first tab). Sep-15 lane already confirmed live `config.toml:1082-1083`.
- Hypothesis: none remaining; declarative side done.
- Fix direction: none.
- Owner-gated vs agent-executable: owner-gated only (physical click-confirm on the bar). Zero Nix work.
- Suggested bd comment (do NOT post): `Triage 2026-09-20: still wired (settings.toml:1238 left=panel-toggle control-center home). Needs only your physical click-confirm on the bar — then this can close.`

## Summary table

| issue | signal 24h | fix direction | gate |
| --- | --- | --- | --- |
| jfo close-deadlock | clean, mitigations live | none (runbook banked) | owner repro/capture |
| 7vu ghost freeze | clean, mitigations live | distinguisher first | owner live observation |
| ab2 flicker | clean, VRR-off LANDED (481b19e4) | eyeball watch | owner confirm |
| gw0 desaturation | REGRESSION RISK (gw5 ladder vs Sep-14 opaque fix) | re-opaque if confirmed | owner 30s visual, then agent edit |
| 6em clock action | wired tree+live | none | owner click-confirm |
