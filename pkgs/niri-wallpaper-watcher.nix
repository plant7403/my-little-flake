{
  lib,
  writeShellApplication,
  python3,
  niri,
  noctalia,
}:
# niri-wallpaper-watcher — per-workspace wallpaper daemon (my-little-flake-iafd).
# Subscribes to `niri msg --json event-stream`; on workspace activation sets the
# wallpaper on the activating output via Noctalia IPC. Runs as a home-manager
# systemd user service (see home-manager/desktop/niri-wallpaper-watcher.nix).
writeShellApplication {
  name = "niri-wallpaper-watcher";
  runtimeInputs = [
    python3
    niri
    noctalia
  ];
  text = ''
    # Interface notes (verified Sep-2026, niri 26.04, Noctalia `msg --help`):
    # - event-stream emits one JSON object per line. First event is always
    #   {"WorkspacesChanged": {"workspaces": [...]}} (full snapshot, so no
    #   separate `niri msg workspaces` call is needed). Workspace activation
    #   arrives as {"WorkspaceActivated": {"id": <u64>, "focused": <bool>}}
    #   (niri-ipc Event enum, YaLTeR/niri niri-ipc/src/lib.rs) followed by a
    #   WorkspacesChanged refresh. Workspace objects carry {id, idx, name,
    #   output, is_active, is_focused, ...}; idx is the 1-based position on
    #   its output, output is the connector name (eDP-1, HDMI-A-1, ...).
    # - Noctalia set syntax: `noctalia msg wallpaper-set [connector] <path>`
    #   (persisted); read-only probe: `noctalia msg wallpaper-get [connector]`.
    #   Connector vocabulary matches niri output names 1:1 — verified: the
    #   live state's [wallpaper.monitors] keys (HDMI-A-1, eDP-1, winit) equal
    #   `niri msg --json outputs` keys, and wallpaperctl already resolves the
    #   focused connector via `niri msg focused-output` for wallpaper-get.
    # - Favorites source: the LIVE state file
    #   ~/.local/state/noctalia/settings.toml [[wallpaper.favorite]] entries
    #   (wallpaperctl precedent: the state file is the live source; the repo
    #   home-manager/config/settings.toml is only the deployed seed and can
    #   drift — observed 5 curated vs 3 live). FALLBACK_FAVORITES below mirrors
    #   the 5 curated repo paths for when the state file is missing/empty.
    # Mapping: favorite = favorites[(idx-1) % len(favorites)] (wrap-around for
    # workspaces beyond the favorite count). Set is issued per activating
    # output, skipped when unchanged (last-applied tracked per output, seeded
    # lazily via wallpaper-get so service start alone changes nothing), with
    # 300ms settle-on-last debounce against switch spam.
    exec python3 - "$@" <<'PYEOF'
    import json
    import os
    import select
    import subprocess
    import sys
    import time
    import tomllib

    DEBOUNCE_SEC = 0.3

    # Fallback mirror of the 5 curated [[wallpaper.favorite]] paths in
    # home-manager/config/settings.toml (used only when the live state file
    # has no favorites; keep in sync when the curated set changes).
    FALLBACK_FAVORITES = [
        "/home/inti/Pictures/Wallpapers/wallhaven-k7wor1.jpg",
        "/home/inti/Pictures/Wallpapers/bright/wallhaven-d8d8q3.jpg",
        "/home/inti/Pictures/Wallpapers/bright/wallhaven-w5x5r6.jpg",
        "/home/inti/Pictures/Wallpapers/bright/wallhaven-k8d7zm.png",
        "/home/inti/Pictures/Wallpapers/wallhaven-k8d761.png",
    ]

    STATE_FILE = os.path.join(
        os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")),
        "noctalia",
        "settings.toml",
    )

    def log(msg):
        print(f"niri-wallpaper-watcher: {msg}", file=sys.stderr, flush=True)

    def load_favorites():
        try:
            with open(STATE_FILE, "rb") as f:
                st = tomllib.load(f)
        except OSError as e:
            log(f"warn: state file unreadable ({e}); using fallback favorites")
            return list(FALLBACK_FAVORITES)
        favs = [
            fav.get("path")
            for fav in (st.get("wallpaper", {}).get("favorite", []) or [])
            if isinstance(fav, dict) and fav.get("path")
        ]
        if not favs:
            log("warn: no [[wallpaper.favorite]] in state file; using fallback favorites")
            return list(FALLBACK_FAVORITES)
        return favs

    def wallpaper_get(output):
        try:
            p = subprocess.run(
                ["noctalia", "msg", "wallpaper-get", output],
                capture_output=True, text=True, timeout=10,
            )
        except (OSError, subprocess.TimeoutExpired) as e:
            log(f"warn: wallpaper-get {output} failed: {e}")
            return None
        return p.stdout.strip() or None

    def wallpaper_set(output, path):
        try:
            p = subprocess.run(
                ["noctalia", "msg", "wallpaper-set", output, path],
                capture_output=True, text=True, timeout=30,
            )
        except (OSError, subprocess.TimeoutExpired) as e:
            log(f"warn: wallpaper-set {output} {path} failed: {e}")
            return False
        if p.returncode != 0:
            log(f"warn: wallpaper-set {output} {path}: {p.stderr.strip()}")
            return False
        return True

    def apply(output, idx, last):
        favs = load_favorites()
        if not favs:
            return
        # idx is 1-based on its output; wrap around the favorite list.
        target = favs[(idx - 1) % len(favs)]
        if not os.path.isfile(target):
            log(f"warn: skip {output} idx={idx}: missing image {target}")
            return
        if output not in last:
            # Lazy seed from live state: a bare service start must not
            # change anything unless the mapping actually differs.
            last[output] = wallpaper_get(output)
        if last.get(output) == target:
            return
        log(f"set {output} idx={idx} -> {target}")
        if wallpaper_set(output, target):
            last[output] = target

    def main():
        proc = subprocess.Popen(
            ["niri", "msg", "--json", "event-stream"],
            stdout=subprocess.PIPE, text=True, bufsize=1,
        )
        table = {}  # workspace id -> (idx, output)
        last = {}  # output -> last applied wallpaper path
        pending = None  # (output, idx, deadline_mono)

        def candidate_from_workspaces(workspaces):
            for ws in workspaces:
                if not isinstance(ws, dict):
                    continue
                try:
                    table[ws["id"]] = (ws["idx"], ws["output"])
                except KeyError:
                    continue
                if ws.get("is_focused"):
                    return (ws.get("output"), ws.get("idx"))
            return None

        def handle_event(obj):
            nonlocal pending
            if not isinstance(obj, dict) or len(obj) != 1:
                return
            kind, payload = next(iter(obj.items()))
            cand = None
            if kind == "WorkspacesChanged" and isinstance(payload, dict):
                ws = payload.get("workspaces")
                if isinstance(ws, list):
                    cand = candidate_from_workspaces(ws)
            elif kind == "WorkspaceActivated" and isinstance(payload, dict):
                # Focused activation only; resolve idx/output via the table
                # built from WorkspacesChanged snapshots.
                if payload.get("focused") and payload.get("id") in table:
                    idx, output = table[payload["id"]]
                    cand = (output, idx)
            if cand and cand[0] and isinstance(cand[1], int):
                pending = (cand[0], cand[1], time.monotonic() + DEBOUNCE_SEC)

        def wait_line(timeout):
            if timeout is None:
                return proc.stdout.readline()
            r, _, _ = select.select([proc.stdout], [], [], timeout)
            if not r:
                return None
            return proc.stdout.readline()

        while True:
            timeout = None
            if pending is not None:
                timeout = max(0.0, pending[2] - time.monotonic())
                if timeout <= 0:
                    output, idx, _ = pending
                    pending = None
                    apply(output, idx, last)
                    continue
            line = wait_line(timeout)
            if line is None:
                # Debounce window expired with no new event: settle on last.
                output, idx, _ = pending
                pending = None
                apply(output, idx, last)
                continue
            if not line:
                log("event-stream EOF; exiting (Restart=on-failure will revive)")
                return 1
            line = line.strip()
            if not line:
                continue
            try:
                handle_event(json.loads(line))
            except json.JSONDecodeError as e:
                log(f"warn: bad event line: {e}")

    if __name__ == "__main__":
        sys.exit(main())
    PYEOF
  '';
  meta = with lib; {
    description = "Per-workspace wallpaper daemon: follows niri workspace activation and sets the wallpaper per output via Noctalia IPC";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "niri-wallpaper-watcher";
  };
}
