#!/usr/bin/env python3
"""Subset of hyprctl used by faminec/terminal-widgets, backed by `niri msg`.

The plugin needs only window listing, monitor geometry, spawn, resize, move,
focus and close. Live captures stay mock: grim -T needs Hyprland's stable toplevel
id, which niri does not expose.
"""

import glob
import json
import os
import re
import shlex
import subprocess
import sys
import time

_socket = None


def niri(*args):
    global _socket
    if _socket is None:
        _socket = os.environ.get("NIRI_SOCKET")
        if not _socket:
            socks = sorted(glob.glob(f"/run/user/{os.getuid()}/niri.wayland-*.sock"))
            if not socks:
                raise RuntimeError("no niri socket found")
            _socket = socks[-1]
    env = {**os.environ, "NIRI_SOCKET": _socket}
    return subprocess.run(["niri", "msg", *args], env=env, capture_output=True, text=True)


def check(result):
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip())
    return result


def niri_json(*args):
    return json.loads(check(niri("-j", *args)).stdout)


def lua_unquote(raw):
    out = []
    index = 0
    while index < len(raw):
        char = raw[index]
        if char == "\\" and index + 1 < len(raw):
            nxt = raw[index + 1]
            out.append({"n": "\n", "r": "\r", "t": "\t"}.get(nxt, nxt))
            index += 2
        else:
            out.append(char)
            index += 1
    return "".join(out)


def find_window(selector, attempts=1):
    for _ in range(attempts):
        for win in niri_json("windows"):
            ident = int(win["id"])
            if selector.startswith("address:"):
                try:
                    target = int(selector.split(":", 1)[1], 16)
                except ValueError:
                    continue
                if ident == target:
                    return win
            elif selector.startswith("class:"):
                pattern = selector[len("class:") :].strip("^$")
                if win.get("app_id") == pattern:
                    return win
            elif win.get("app_id") == selector:
                return win
        if attempts > 1:
            time.sleep(0.1)
    return None


def make_floating(win):
    if win.get("is_floating"):
        return win
    wid = str(win["id"])
    check(niri("action", "move-window-to-floating", "--id", wid))
    return next((w for w in niri_json("windows") if str(w["id"]) == wid), win)


def clients():
    outputs = {str(w["id"]): w.get("output", "") for w in niri_json("workspaces")}
    result = []
    for win in niri_json("windows"):
        layout = win.get("layout") or {}
        at = layout.get("tile_pos_in_workspace_view") or [0, 0]
        size = layout.get("window_size") or [0, 0]
        result.append(
            {
                "address": hex(int(win["id"])),
                # shortcut: niri has no stable toplevel id, so live captures stay mock
                "stableId": "",
                "class": win.get("app_id", ""),
                "title": win.get("title", ""),
                "at": [int(at[0]), int(at[1])],
                "size": [int(size[0]), int(size[1])],
                # shortcut: single-output host; 0,0 matches Noctalia's screen box
                "monitor": outputs.get(str(win.get("workspace_id")), ""),
                "workspace": {"id": win.get("workspace_id")},
                "hidden": False,
                "mapped": True,
            }
        )
    return result


def monitors():
    result = []
    for name, output in niri_json("outputs").items():
        logical = output.get("logical") or {}
        result.append(
            {
                "id": name,
                "name": name,
                "x": 0,
                "y": 0,
                "width": int(logical.get("width", 1920)),
                "height": int(logical.get("height", 1080)),
            }
        )
    return result


def layers():
    # shortcut: niri's layer list has no geometry; previews remain mock-only
    return {}


def spawn(expression):
    match = re.match(r'^hl\.dsp\.exec_cmd\("((?:[^"\\]|\\.)*)",\s*\{', expression)
    if not match:
        return False
    argv = shlex.split(lua_unquote(match.group(1)))
    check(niri("action", "spawn", "--", *argv))
    if "--class" in argv:
        cls = argv[argv.index("--class") + 1]
        win = find_window(f"class:^{cls}$", attempts=20)
        if win:
            make_floating(win)
    return True


def geometry_change(expression):
    match = re.match(
        r'^hl\.dsp\.window\.(move|resize)\(\{\s*x\s*=\s*(-?\d+),\s*y\s*=\s*(-?\d+),'
        r'\s*window\s*=\s*"((?:[^"\\]|\\.)*)"\s*\}\)$',
        expression,
    )
    if not match:
        return False
    action, first, second, selector = match.groups()
    win = find_window(lua_unquote(selector), attempts=20)
    if not win:
        raise RuntimeError("no niri window for " + selector)
    win = make_floating(win)
    wid = str(win["id"])
    if action == "resize":
        check(niri("action", "set-window-width", "--id", wid, first))
        check(niri("action", "set-window-height", "--id", wid, second))
    else:
        at = (win.get("layout") or {}).get("tile_pos_in_workspace_view") or [0, 0]
        dx, dy = int(first) - int(at[0]), int(second) - int(at[1])
        check(
            niri(
                "action",
                "move-floating-window",
                "--id",
                wid,
                "-x",
                f"{dx:+d}",
                "-y",
                f"{dy:+d}",
            )
        )
    return True


def window_change(expression):
    match = re.match(
        r'^hl\.dsp\.(focus|window\.close)\(\{\s*window\s*=\s*"((?:[^"\\]|\\.)*)"\s*\}\)$',
        expression,
    )
    if not match:
        return False
    action, selector = match.groups()
    win = find_window(lua_unquote(selector), attempts=20)
    if not win:
        raise RuntimeError("no niri window for " + selector)
    command = "focus-window" if action == "focus" else "close-window"
    check(niri("action", command, "--id", str(win["id"])))
    return True


def main(args):
    if args[:1] == ["clients"] and "-j" in args:
        _json_out(clients())
    elif args[:1] == ["monitors"] and "-j" in args:
        _json_out(monitors())
    elif args[:1] == ["layers"] and "-j" in args:
        # shortcut: niri's layer list has no geometry; previews remain mock-only
        _json_out(layers())
    elif args[:1] == ["dispatch"] and len(args) == 2:
        expression = args[1]
        if not (spawn(expression) or geometry_change(expression) or window_change(expression)):
            raise RuntimeError("unsupported hyprctl dispatch: " + expression)
    else:
        raise RuntimeError("unsupported hyprctl call: " + " ".join(args))


def _json_out(value):
    print(json.dumps(value))


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (RuntimeError, ValueError, subprocess.SubprocessError, KeyError, IndexError) as exc:
        print("hyprctl-niri: " + str(exc), file=sys.stderr)
        sys.exit(1)
