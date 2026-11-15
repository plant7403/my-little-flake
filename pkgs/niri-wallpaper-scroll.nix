{
  lib,
  writeShellApplication,
  python3,
  niri,
  noctalia,
  mpvpaper,
}:
# niri-wallpaper-scroll — vertical wallpaper pan that follows niri workspaces.
#
# Why not niri's own scrolling: a background-layer surface scrolls WITH the
# workspace (identical copies sliding past each other, seam + doubling against
# the static noctalia-backdrop; see 0rfl in home-manager/niri.nix). Instead one
# mpvpaper surface per output sits on the `background` layer, pinned in the
# niri backdrop (see NWS_LAYER), showing the SAME image Noctalia has
# selected, zoomed so there is vertical slack, and this daemon pans it through
# mpv's JSON IPC (video-pan-y) with an eased animation on every workspace
# change. Workspace idx 1 shows the top of the image, idx NWS_STEPS the bottom.
#
# Smoothness: mpv signals a redraw of a still image only ~10x/s when its pan
# changes, so stock mpvpaper stutters. mpvpaper-force-redraw.patch adds
# SIGUSR1/SIGUSR2 (redraw on a ~16ms timer on/off); the daemon holds SIGUSR1
# for the duration of each pan. `profile=fast` (bilinear, no dither) keeps a
# frame cheap enough for an integrated GPU to hold ~60 fps.
#
# Tunables (env, set from home-manager/desktop/niri-wallpaper-scroll.nix):
#   NWS_ZOOM         extra zoom, log2 (0.35 = 1.27x); more zoom = more travel
#   NWS_STEPS        workspace count that spans the full travel (idx clamps)
#   NWS_DURATION_MS  pan animation length
#   NWS_LAYER        mpvpaper layer-shell layer. Must stay `background` and the
#                    niri rule `place-within-backdrop` must match ^mpvpaper$
#                    (home-manager/niri.nix): bottom-layer and unpinned
#                    background surfaces scroll WITH the workspace, exposing
#                    Noctalia's static wallpaper/backdrop underneath mid-switch.
let
  mpvpaperForceRedraw = mpvpaper.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./mpvpaper-force-redraw.patch ];
  });
in
writeShellApplication {
  name = "niri-wallpaper-scroll";
  runtimeInputs = [
    python3
    niri
    noctalia
    mpvpaperForceRedraw
  ];
  text = ''
    exec python3 - "$@" <<'PYEOF'
    import json
    import os
    import select
    import signal
    import socket
    import subprocess
    import sys
    import time

    ZOOM = float(os.environ.get("NWS_ZOOM", "0.35"))
    STEPS = max(2, int(os.environ.get("NWS_STEPS", "6")))
    DURATION = float(os.environ.get("NWS_DURATION_MS", "400")) / 1000.0
    LAYER = os.environ.get("NWS_LAYER", "background")
    FRAME = 1.0 / 60.0
    POLL = 1.0
    RESTART_BACKOFF = 5.0

    RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    STATE_FILE = os.path.join(
        os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")),
        "noctalia",
        "settings.toml",
    )

    def log(msg):
        print(f"niri-wallpaper-scroll: {msg}", file=sys.stderr, flush=True)

    def run(cmd, timeout=10):
        try:
            p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        except (OSError, subprocess.TimeoutExpired) as e:
            log(f"warn: {cmd[0]} failed: {e}")
            return None
        if p.returncode != 0:
            return None
        return p.stdout.strip()

    def noctalia_wallpaper(output):
        path = run(["noctalia", "msg", "wallpaper-get", output])
        return path if path and os.path.isfile(path) else None

    def logical_sizes():
        raw = run(["niri", "msg", "--json", "outputs"])
        if not raw:
            return {}
        sizes = {}
        for name, info in json.loads(raw).items():
            logical = info.get("logical") if isinstance(info, dict) else None
            if logical:
                sizes[name] = (logical["width"], logical["height"])
        return sizes

    class Mpv:
        """Minimal mpv JSON IPC client over a unix socket."""

        def __init__(self, path):
            self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            self.sock.connect(path)
            self.buf = b""
            self.rid = 0

        def close(self):
            self.sock.close()

        def _read(self, timeout):
            r, _, _ = select.select([self.sock], [], [], timeout)
            if not r:
                return False
            data = self.sock.recv(65536)
            if not data:
                raise ConnectionError("mpv IPC closed")
            self.buf += data
            return True

        def _lines(self):
            while b"\n" in self.buf:
                line, self.buf = self.buf.split(b"\n", 1)
                try:
                    yield json.loads(line)
                except ValueError:
                    continue

        def command(self, *args, timeout=2.0):
            self.rid += 1
            rid = self.rid
            msg = {"command": list(args), "request_id": rid}
            self.sock.sendall(json.dumps(msg).encode() + b"\n")
            deadline = time.monotonic() + timeout
            while True:
                for obj in self._lines():
                    if obj.get("request_id") == rid:
                        return obj
                left = deadline - time.monotonic()
                if left <= 0:
                    raise TimeoutError(f"mpv IPC: no reply to {args[0]}")
                self._read(left)

        def fire(self, *args):
            msg = {"command": list(args), "async": True}
            self.sock.sendall(json.dumps(msg).encode() + b"\n")
            while self._read(0):
                pass
            for _ in self._lines():
                pass

    class Output:
        def __init__(self, name, width, height):
            self.name = name
            self.width = width
            self.height = height
            self.sock_path = os.path.join(RUNTIME_DIR, f"niri-wallpaper-scroll-{name}.sock")
            self.proc = None
            self.mpv = None
            self.path = None
            self.restart_at = 0.0
            self.geom_ok = False
            self.forcing = False  # mpvpaper SIGUSR1 (timer redraw) active
            self.force_until = 0.0
            self.maxpan = 0.0
            self.idx = 1
            self.cur = 0.0
            self.src = 0.0
            self.dst = 0.0
            self.t0 = None  # monotonic start of the running animation

        @property
        def animating(self):
            return self.t0 is not None

        @property
        def busy(self):
            return self.t0 is not None or self.forcing

        def force(self, on):
            if self.proc is None or self.forcing == on:
                return
            self.forcing = on
            try:
                self.proc.send_signal(signal.SIGUSR1 if on else signal.SIGUSR2)
            except OSError:
                self.forcing = False

        def pan_for(self, idx):
            frac = (min(max(idx, 1), STEPS) - 1) / (STEPS - 1)
            return self.maxpan * (1.0 - 2.0 * frac)

        def start(self, now):
            path = noctalia_wallpaper(self.name)
            if not path:
                self.restart_at = now + POLL
                return
            try:
                os.unlink(self.sock_path)
            except FileNotFoundError:
                pass
            opts = " ".join([
                f"input-ipc-server={self.sock_path}",
                "profile=fast",
                "image-display-duration=inf",
                "panscan=1.0",
                f"video-zoom={ZOOM}",
                "keepaspect=yes",
                "no-audio",
            ])
            log(f"start {self.name} ({self.width}x{self.height}) -> {path}")
            self.proc = subprocess.Popen(
                ["mpvpaper", "-l", LAYER, "-o", opts, self.name, path],
                stdin=subprocess.DEVNULL,
            )
            self.path = path
            self.mpv = None
            self.geom_ok = False
            self.forcing = False
            self.restart_at = now + RESTART_BACKOFF

        def stop(self):
            if self.mpv is not None:
                self.mpv.close()
                self.mpv = None
            if self.proc is not None:
                if self.proc.poll() is None:
                    self.proc.terminate()
                    try:
                        self.proc.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        self.proc.kill()
                        self.proc.wait()
                self.proc = None
            try:
                os.unlink(self.sock_path)
            except FileNotFoundError:
                pass

        def set_target(self, idx, now):
            self.idx = idx
            if not self.geom_ok:
                return  # snapped to the right pan once geometry is known
            dst = self.pan_for(idx)
            if abs(dst - self.dst) < 1e-6 and not self.animating:
                return
            self.src = self.cur
            self.dst = dst
            self.t0 = now
            self.force(True)

        def sync_geometry(self):
            """Learn the image size from mpv, derive the pan limit, snap to idx."""
            w = self.mpv.command("get_property", "width")
            h = self.mpv.command("get_property", "height")
            if w.get("error") != "success" or h.get("error") != "success":
                return  # image not decoded yet; retried next poll
            iw, ih = w["data"], h["data"]
            cover = max(self.width / iw, self.height / ih)
            shown_h = ih * cover * (2.0 ** ZOOM)
            self.maxpan = max(0.0, (shown_h - self.height) / (2.0 * shown_h))
            self.geom_ok = True
            self.cur = self.dst = self.pan_for(self.idx)
            self.t0 = None
            self.mpv.fire("set_property", "video-pan-y", self.cur)

        def reload(self):
            """Follow Noctalia: show whatever it now has for this output."""
            path = noctalia_wallpaper(self.name)
            if path and path != self.path and self.mpv is not None:
                log(f"{self.name} -> {path}")
                self.mpv.fire("loadfile", path, "replace")
                self.path = path
                self.geom_ok = False

        def tick(self, now):
            if self.mpv is None:
                return
            if self.t0 is None:
                if self.forcing and now >= self.force_until:
                    self.force(False)
                return
            p = 1.0 if DURATION <= 0 else min(1.0, (now - self.t0) / DURATION)
            eased = 1.0 - (1.0 - p) ** 3
            self.cur = self.src + (self.dst - self.src) * eased
            if p >= 1.0:
                self.cur = self.dst
                self.t0 = None
                self.force_until = now + 0.15  # let the last pan value render
            try:
                self.mpv.fire("set_property", "video-pan-y", self.cur)
            except OSError as e:
                log(f"warn: {self.name} IPC write failed: {e}")
                self.drop_ipc()

        def drop_ipc(self):
            self.force(False)
            if self.mpv is not None:
                self.mpv.close()
            self.mpv = None
            self.geom_ok = False

        def supervise(self, now, settings_changed):
            if self.proc is None or self.proc.poll() is not None:
                if self.proc is not None:
                    log(f"warn: mpvpaper for {self.name} exited rc={self.proc.returncode}")
                    self.drop_ipc()
                    self.proc = None
                    self.forcing = False
                if now >= self.restart_at:
                    self.start(now)
                return
            try:
                if self.mpv is None:
                    if not os.path.exists(self.sock_path):
                        return
                    self.mpv = Mpv(self.sock_path)
                if settings_changed:
                    self.reload()
                if not self.geom_ok:
                    self.sync_geometry()
            except (OSError, TimeoutError) as e:
                log(f"warn: {self.name} IPC: {e}")
                self.drop_ipc()

    def main():
        outputs = {}
        table = {}  # workspace id -> (idx, output)
        settings_mtime = None

        ev = subprocess.Popen(
            ["niri", "msg", "--json", "event-stream"], stdout=subprocess.PIPE,
        )
        fd = ev.stdout.fileno()
        buf = b""

        def on_workspaces(workspaces):
            table.clear()
            active = {}
            for ws in workspaces:
                if not isinstance(ws, dict) or "id" not in ws:
                    continue
                table[ws["id"]] = (ws.get("idx"), ws.get("output"))
                if ws.get("is_active") and ws.get("output") and isinstance(ws.get("idx"), int):
                    active[ws["output"]] = ws["idx"]
            now = time.monotonic()
            for name in [n for n in outputs if n not in active]:
                log(f"output {name} gone")
                outputs.pop(name).stop()
            missing = [n for n in active if n not in outputs]
            if missing:
                sizes = logical_sizes()
                for name in missing:
                    if name in sizes:
                        outputs[name] = Output(name, *sizes[name])
                        outputs[name].start(now)
            for name, idx in active.items():
                if name in outputs:
                    outputs[name].set_target(idx, now)

        def on_activated(payload):
            ref = table.get(payload.get("id"))
            if not ref:
                return
            idx, name = ref
            if name in outputs and isinstance(idx, int):
                outputs[name].set_target(idx, time.monotonic())

        def handle(line):
            try:
                obj = json.loads(line)
            except ValueError:
                return
            if not isinstance(obj, dict) or len(obj) != 1:
                return
            kind, payload = next(iter(obj.items()))
            if not isinstance(payload, dict):
                return
            if kind == "WorkspacesChanged":
                ws = payload.get("workspaces")
                if isinstance(ws, list):
                    on_workspaces(ws)
            elif kind == "WorkspaceActivated":
                on_activated(payload)

        def shutdown(*_):
            raise SystemExit(0)

        signal.signal(signal.SIGTERM, shutdown)
        signal.signal(signal.SIGINT, shutdown)

        next_poll = 0.0
        try:
            while True:
                now = time.monotonic()
                if any(o.busy for o in outputs.values()):
                    timeout = FRAME
                else:
                    timeout = max(0.0, next_poll - now)
                r, _, _ = select.select([fd], [], [], timeout)
                if r:
                    chunk = os.read(fd, 65536)
                    if not chunk:
                        log("event-stream EOF; exiting (Restart=on-failure will revive)")
                        return 1
                    buf += chunk
                    while b"\n" in buf:
                        line, buf = buf.split(b"\n", 1)
                        handle(line)
                now = time.monotonic()
                for o in outputs.values():
                    o.tick(now)
                if now >= next_poll:
                    next_poll = now + POLL
                    try:
                        mtime = os.stat(STATE_FILE).st_mtime_ns
                    except OSError:
                        mtime = settings_mtime
                    changed = settings_mtime is not None and mtime != settings_mtime
                    settings_mtime = mtime
                    for o in outputs.values():
                        o.supervise(now, changed)
        finally:
            for o in outputs.values():
                o.stop()
            if ev.poll() is None:
                ev.terminate()

    if __name__ == "__main__":
        sys.exit(main())
    PYEOF
  '';
  meta = with lib; {
    description = "Vertical wallpaper pan that follows niri workspace changes (mpvpaper + mpv IPC, image taken from Noctalia)";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "niri-wallpaper-scroll";
  };
}
