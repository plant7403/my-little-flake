#!/usr/bin/env python3
"""Signal-shutdown regressions for rotator.py (8jfw).

The 2026-10-17 incident: systemd Stop -> SIGTERM -> _handle_signal ->
_cleanup_warp() -> `warp-cli disconnect`. The rotator is the only thing that
reconnects the tunnel, so the rebuild left WARP down and the whole proxy 503d
with no owner to bring it back (bd my-little-flake-8jfw). A stopping rotator
must leave the tunnel alone: cloudflare-warp owns connection state.

Drives the handler exactly as main() registers it, with every side effect of
the surrounding main() body stubbed; only the signal handler itself is real.
"""

import signal
import sys
from pathlib import Path

import pytest

SRC_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SRC_DIR))

import rotator


class _StubThread:
    """A Thread stub that never runs: main() adds nothing observable here."""

    def __init__(self, *args, **kwargs):
        pass

    def start(self):
        pass


def _register_handler_via_main(monkeypatch) -> dict:
    """Run main() far enough to capture the HR-aware signal registrations.

    Everything main() touches before registering the handlers is stubbed, so
    the recorded handlers are the REAL production handler objects.
    """
    handlers = {}
    monkeypatch.setattr(rotator.signal, "signal", lambda sig, fh: handlers.setdefault(sig, fh))
    monkeypatch.setattr(rotator.threading, "Thread", _StubThread)

    def _stop_sleeping(_seconds):
        raise SystemExit("main-loop-break")

    monkeypatch.setattr(rotator.time, "sleep", _stop_sleeping)
    monkeypatch.setattr(rotator, "elevate", lambda: None)
    monkeypatch.setattr(rotator, "load_proxy_list", lambda: None)
    monkeypatch.setattr(rotator, "get_public_ip", lambda: "192.0.2.1")
    monkeypatch.setattr(rotator, "warp_preflight", lambda: None)

    with pytest.raises(SystemExit):
        rotator.main()

    for sig in (signal.SIGTERM, signal.SIGINT):
        assert sig in handlers, f"main() did not register a handler for {sig}"
    return handlers


def test_sigterm_leaves_warp_alone(monkeypatch):
    """SIGTERM must not run any warp-cli verb, least of all `disconnect`."""
    handlers = _register_handler_via_main(monkeypatch)

    warp_calls = []

    def _record(*args, **kwargs):
        warp_calls.append((args, kwargs))
        return {"ok": True}

    monkeypatch.setattr(rotator, "_run_warp_cli", _record)
    monkeypatch.setattr(rotator, "_cleanup_warp", _record)

    sig_handler = handlers[signal.SIGTERM]
    with pytest.raises(SystemExit):
        sig_handler(signal.SIGTERM, None)

    # The regression: pre-fix this handler called _cleanup_warp(), which runs
    # `warp-cli disconnect` and depends on warp-cli being present at all.
    assert warp_calls == [], (
        "SIGTERM handler invoked WARP cleanup; a stopping rotator must leave "
        "the tunnel alone (bd my-little-flake-8jfw)"
    )


def test_sigint_leaves_warp_alone(monkeypatch):
    """SIGINT is registered on the same handler and must behave identically."""
    handlers = _register_handler_via_main(monkeypatch)

    warp_calls = []
    monkeypatch.setattr(
        rotator, "_run_warp_cli", lambda *a, **k: warp_calls.append((a, k)) or {"ok": True}
    )
    monkeypatch.setattr(rotator, "_cleanup_warp", lambda *a, **k: warp_calls.append(("cleanup",)))

    sig_handler = handlers[signal.SIGINT]
    with pytest.raises(SystemExit):
        sig_handler(signal.SIGINT, None)

    assert warp_calls == [], (
        "SIGINT handler invoked WARP cleanup; same blast radius as SIGTERM "
        "(bd my-little-flake-8jfw)"
    )


def test_registration_handler_wiring_priority(monkeypatch):
    """Both real signals must route to the same handler object.

    The 8jfw damage came from whichever of the two fired first on a rebuild
    (SIGTERM). If only one of the two were patched, the other would silently
    keep the destructive path alive.
    """
    handlers = _register_handler_via_main(monkeypatch)
    assert handlers[signal.SIGTERM] is handlers[signal.SIGINT]
