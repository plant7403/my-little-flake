#!/usr/bin/env python3
"""Resilience regression tests for rotator.py (wnyr + 5pgj).

Verifies that the scheduler survives sqlite corruption and that transport
failures in the health monitor are classified, counted, and surfaced.
"""

import os
import sys
import time
import threading
import tempfile
import shutil
from pathlib import Path
from unittest.mock import patch
import pytest

# Ensure the src directory is on sys.path so we can import rotator
SRC_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SRC_DIR))

import rotator


_REAL_REPAIR = rotator._repair_warp_registration


@pytest.fixture(autouse=True)
def no_host_warp(monkeypatch):
    """The scheduler runs the registration repair every tick; keep it off the host's warp-cli."""
    monkeypatch.setattr(rotator, "_repair_warp_registration", lambda _bin: False)


@pytest.fixture(autouse=True)
def no_host_nym(monkeypatch):
    """The scheduler skips WARP rotation while NymVPN is connected; these tests must not
    depend on whether the host running them has the VPN up."""
    monkeypatch.setattr(rotator, "_nym_status", lambda: None)


# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------


def _make_corrupt_db(tmp_path: Path) -> Path:
    """Create a sqlite file that is corrupt."""
    db = tmp_path / "metrics.db"
    # Write bytes that are not a valid sqlite database
    db.write_bytes(b"NOT A SQLITE DATABASE" + b"\x00" * 200)
    return db


def _make_healthy_db(tmp_path: Path) -> Path:
    """Create a healthy sqlite DB with the required schema."""
    db = tmp_path / "metrics.db"
    import sqlite3
    conn = sqlite3.connect(db)
    try:
        conn.execute("""
            CREATE TABLE IF NOT EXISTS active_flow_leases (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                lease_id TEXT NOT NULL UNIQUE,
                created_at REAL NOT NULL,
                expires_at REAL NOT NULL,
                provider TEXT,
                model TEXT
            )
        """)
        conn.commit()
    finally:
        conn.close()
    return db


def _make_stub_rotate_warp():
    """Return a stub for rotator.rotate_warp that records calls and fails."""
    calls = []

    def _stub(reason: str = "Triggered", *, force: bool = False) -> bool:
        calls.append({"reason": reason, "force": force})
        # A pure recorder. It deliberately does NOT touch
        # _consecutive_rotation_failures: that counter is the module's, and a
        # stub that inflates it makes every "the counter rose" assertion
        # pass whether or not the loop under test did anything -- the stub ran
        # either way. Tests assert on `calls` instead.
        return False

    _stub.calls = calls
    return _stub


def _run_periodic_loop(interval: float, stop_event: threading.Event, timeout: float = 5.0):
    """Run periodic_rotation_loop in a thread, return the thread."""
    t = threading.Thread(target=rotator.periodic_rotation_loop, args=(interval, stop_event), daemon=True)
    t.start()
    # Wait for the thread to do at least one tick
    start = time.monotonic()
    while t.is_alive() and time.monotonic() - start < timeout:
        time.sleep(0.02)
    return t


def _run_health_loop(endpoint: str, interval: float, initial_delay: int, max_retries: int,
                     stop_event: threading.Event, timeout: float = 5.0):
    """Run health_check_loop in a thread, return the thread."""
    t = threading.Thread(
        target=rotator.health_check_loop,
        args=(endpoint, interval, initial_delay, max_retries, stop_event),
        daemon=True,
    )
    t.start()
    start = time.monotonic()
    while t.is_alive() and time.monotonic() - start < timeout:
        time.sleep(0.02)
    return t


# -----------------------------------------------------------------------------
# wnyr: corrupt sqlite -> scheduler alive + failure counter rises
# -----------------------------------------------------------------------------


def test_wnyr_corrupt_sqlite_scheduler_alive_and_counter_rises(monkeypatch, tmp_path):
    """wnyr: corrupt metrics DB -> periodic_rotation_loop survives and failure counter rises."""
    # Point the module at our temp DB
    corrupt_db = _make_corrupt_db(tmp_path)
    monkeypatch.setattr(rotator, "FLOW_LEASE_DB_PATH", corrupt_db)

    # Deterministically make rotate_warp fail fast without real network
    stub = _make_stub_rotate_warp()
    monkeypatch.setattr(rotator, "rotate_warp", stub)
    # Also avoid get_public_ip network calls inside rotate_warp
    monkeypatch.setattr(rotator, "get_public_ip", lambda: "1.2.3.4")

    # Reset counter before test
    rotator._consecutive_rotation_failures = 0
    rotator._last_rotation_failure = None

    stop_event = threading.Event()
    # Very short interval so force_after = max(2, interval//60) = 2
    interval = 0.05

    t = _run_periodic_loop(interval, stop_event, timeout=3.0)

    # Assert: thread is still alive after the first tick
    assert t.is_alive(), "Scheduler thread died on corrupt DB"

    # Let it run a few more ticks so forced rotation occurs (force_after=2)
    time.sleep(0.15)

    # The observable contract: the scheduler reached a rotation decision and
    # kept running. Before the fix the sqlite failure escaped the tick, the
    # thread target died, and `calls` stayed empty while /health stayed green.
    assert len(stub.calls) >= 1, (
        f"Scheduler never reached a rotation decision; calls={stub.calls}"
    )

    # Assert: thread still alive
    assert t.is_alive(), "Scheduler thread died after forced rotation"

    stop_event.set()
    t.join(timeout=1.0)


def test_wnyr_control_healthy_table_scheduler_rotates(monkeypatch, tmp_path):
    """Control: healthy table -> scheduler runs and rotation succeeds."""
    healthy_db = _make_healthy_db(tmp_path)
    monkeypatch.setattr(rotator, "FLOW_LEASE_DB_PATH", healthy_db)

    # Stub rotate_warp to succeed by recording a distinct egress IP
    calls = []

    def _stub_success(reason: str = "Triggered", *, force: bool = False) -> bool:
        calls.append({"reason": reason, "force": force})
        # Simulate a successful rotation with a different /24
        rotator._current_ip = "10.0.0.1"
        rotator.rotation_count += 1
        rotator._consecutive_rotation_failures = 0
        rotator._last_rotation_failure = None
        rotator._last_successful_rotation = time.strftime("%Y-%m-%d %H:%M:%S", time.localtime())
        return True

    monkeypatch.setattr(rotator, "rotate_warp", _stub_success)
    monkeypatch.setattr(rotator, "get_public_ip", lambda: "10.0.0.1")

    rotator._consecutive_rotation_failures = 0
    rotator.rotation_count = 0
    rotator._current_ip = "1.2.3.4"

    stop_event = threading.Event()
    interval = 0.05

    t = _run_periodic_loop(interval, stop_event, timeout=3.0)

    time.sleep(0.15)  # allow at least 2 ticks

    assert t.is_alive(), "Scheduler thread died on healthy DB"
    assert rotator.rotation_count >= 1, "Expected at least one successful rotation"
    assert rotator._consecutive_rotation_failures == 0, "Expected zero consecutive failures"

    stop_event.set()
    t.join(timeout=1.0)


# -----------------------------------------------------------------------------
# 5pgj: transport failures in health_check_loop are classified and counted
# -----------------------------------------------------------------------------


def _make_urlopen_raiser(exception_class):
    """Factory for a urlopen that raises a specific exception."""
    def _raiser(req, timeout=10):
        raise exception_class("simulated")
    return _raiser


def _make_http_error_raiser(status_code):
    from urllib.error import HTTPError
    def _raiser(req, timeout=10):
        raise HTTPError(
            url=req.full_url if hasattr(req, 'full_url') else "http://example.com",
            code=status_code,
            msg=f"HTTP {status_code}",
            hdrs={},
            fp=None,
        )
    return _raiser


@pytest.mark.parametrize("exc_class", [
    ConnectionError,      # covers ConnectionResetError
    TimeoutError,
    OSError,              # network unreachable
])
def test_5pgj_transport_failure_increments_counter_and_rotates(monkeypatch, exc_class):
    """5pgj: transport failures (URLError/ConnectionResetError/TimeoutError/OSError)
    increment the failure counter and trigger rotation."""
    # Stub urlopen to raise the exception
    monkeypatch.setattr(rotator, "urlopen", _make_urlopen_raiser(exc_class))
    # Make rotate_warp fail fast and increment counter (simulate real failure path)
    stub = _make_stub_rotate_warp()
    monkeypatch.setattr(rotator, "rotate_warp", stub)
    monkeypatch.setattr(rotator, "get_public_ip", lambda: "1.2.3.4")

    rotator._consecutive_rotation_failures = 0
    rotator._last_rotation_failure = None

    stop_event = threading.Event()
    # max_retries=1 so rotation triggers quickly
    interval = 0.05
    max_retries = 1

    t = _run_health_loop("http://example.com", interval, 1, max_retries, stop_event, timeout=3.0)

    # Wait for a few ticks to exceed max_retries
    time.sleep(0.2)

    assert t.is_alive(), f"Health check thread died on {exc_class.__name__}"

    # The discriminating assertion is that the loop CALLED rotate_warp. The
    # stub deliberately does not touch the failure counter, so asserting the
    # counter here would only prove the stub ran -- true whether or not the
    # loop classified the failure. Before the fix a transport failure fell
    # through to a bare handler and produced zero calls.
    assert len(stub.calls) >= 1, f"Expected rotate_warp call on {exc_class.__name__}"

    stop_event.set()
    t.join(timeout=1.0)


def test_5pgj_control_http_500_still_behaves(monkeypatch):
    """Control: HTTP 500 still increments server_error_count and rotates after max_retries."""
    monkeypatch.setattr(rotator, "urlopen", _make_http_error_raiser(500))
    stub = _make_stub_rotate_warp()
    monkeypatch.setattr(rotator, "rotate_warp", stub)
    monkeypatch.setattr(rotator, "get_public_ip", lambda: "1.2.3.4")

    rotator._consecutive_rotation_failures = 0
    rotator._last_rotation_failure = None

    stop_event = threading.Event()
    interval = 0.05
    max_retries = 1

    t = _run_health_loop("http://example.com", interval, 1, max_retries, stop_event, timeout=3.0)

    time.sleep(0.2)

    assert t.is_alive(), "Health check thread died on HTTP 500"

    assert len(stub.calls) >= 1, "Expected rotate_warp call on HTTP 500"

    stop_event.set()
    t.join(timeout=1.0)


# Cleanup



# -----------------------------------------------------------------------------
# WARP registration self-repair
# -----------------------------------------------------------------------------


def _fake_warp_cli(monkeypatch, show_rc, new_results):
    """Record warp-cli verbs; `registration new` pops its result from new_results."""
    from types import SimpleNamespace as NS
    seen = []

    def run(warp_bin, *args, check=False):
        seen.append(args)
        if args == ("registration", "show"):
            return NS(returncode=show_rc, stdout="", stderr="Error: Missing registration" if show_rc else "")
        if args == ("registration", "new"):
            return NS(returncode=new_results.pop(0), stdout="", stderr="")
        return NS(returncode=0, stdout="", stderr="")

    monkeypatch.setattr(rotator, "_run_warp_cli", run)
    monkeypatch.setattr(rotator.time, "sleep", lambda _s: None)
    return seen


def test_repair_recreates_missing_registration_after_retries(monkeypatch):
    seen = _fake_warp_cli(monkeypatch, show_rc=1, new_results=[1, 1, 0])
    assert _REAL_REPAIR("warp-cli") is True
    assert seen == [("registration", "show"), ("registration", "new"), ("registration", "new"),
                    ("registration", "new"), ("connect",)]


def test_repair_gives_up_after_four_failures(monkeypatch):
    seen = _fake_warp_cli(monkeypatch, show_rc=1, new_results=[1, 1, 1, 1])
    assert _REAL_REPAIR("warp-cli") is False
    assert ("connect",) not in seen


def test_repair_is_noop_when_registration_exists(monkeypatch):
    seen = _fake_warp_cli(monkeypatch, show_rc=0, new_results=[])
    assert _REAL_REPAIR("warp-cli") is False
    assert seen == [("registration", "show")]


def test_scheduler_repairs_registration_while_nym_skips_rotation(monkeypatch):
    repaired, rotated = [], []
    monkeypatch.setattr(rotator, "_nym_status", lambda: (True, "1.2.3.4"))
    monkeypatch.setattr(rotator, "_repair_warp_registration", lambda b: repaired.append(b) or False)
    monkeypatch.setattr(rotator, "rotate_warp", lambda *a, **k: rotated.append(1))

    stop_event = threading.Event()
    t = threading.Thread(target=rotator.periodic_rotation_loop, args=(0.02, stop_event), daemon=True)
    t.start()
    time.sleep(0.2)
    stop_event.set()
    t.join(timeout=1.0)

    assert repaired and not rotated


if __name__ == "__main__":
    pytest.main([__file__, "-v"])