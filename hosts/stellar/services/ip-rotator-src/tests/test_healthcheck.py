"""Regression tests for the schema-v2 healthcheck.

The checks in ``rotator.py``/``server.py`` decide the status operators see, so
these tests pin the two failure modes that matter: a dependency that is only
half-alive must not read as PASS ("Connecting" is not "Connected"), and a
composite status must not call a service healthy while one of its checks says
FAIL. They are pure unit tests against the snapshot builders; no network or
real ``warp-cli`` is involved.
"""

import asyncio
import copy
import sys
import time
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import diagnose  # noqa: E402
import rotator  # noqa: E402
import server  # noqa: E402


WARP_OK = {
    "available": True,
    "reachable": True,
    "connected": True,
    "state": "Connected",
    "network": "stable",
    "latency_ms": 12.0,
    "checked_at": "2026-11-13T12:00:00+0000",
}
NYM_OK = {
    "available": True,
    "connected": True,
    "exit": "1.2.3.4",
    "state": "Connected",
    "checked_at": "2026-11-13T12:00:00+0000",
}
EGRESS_OK = {"ip": "5.6.7.8", "stale": False, "age_seconds": 1.0}
PROBE_OK = {
    "endpoint": "https://example.test/",
    "checked_at": "2026-11-13T12:00:00+0000",
    "ok_at": "2026-11-13T12:00:00+0000",
    "status_code": 200,
    "latency_ms": 9.0,
    "consecutive_failures": 0,
}


@pytest.fixture
def healthy_rotation(monkeypatch):
    monkeypatch.setattr(rotator, "_consecutive_rotation_failures", 0)
    monkeypatch.setattr(rotator, "_last_rotation_failure", None)
    monkeypatch.setattr(rotator, "_last_successful_rotation", "2026-11-13 12:00:00")
    monkeypatch.setattr(rotator, "rotation_count", 4)


# ---------------------------------------------------------------------------
# rotator: parsing and per-requirement verdicts
# ---------------------------------------------------------------------------


def test_parse_warp_status_distinguishes_connecting_from_connected():
    connected = rotator.parse_warp_status("Status update: Connected\nNetwork: stable")
    assert connected["connected"] is True
    assert connected["state"] == "Connected"
    assert connected["network"] == "stable"
    assert connected["loss_percent"] is None

    connecting = rotator.parse_warp_status(
        "Status update: Connecting\nReason: Validating SOCKS proxy configuration"
    )
    assert connecting["connected"] is False
    assert connecting["state"] == "Connecting"

    assert rotator.parse_warp_status("Status update: Disconnected")["connected"] is False
    assert rotator.parse_warp_status("") == {
        "state": "unknown", "network": None, "connected": False,
        "loss_percent": None, "rtt_ms": None,
    }


def test_parse_warp_status_reads_json_quality_evidence():
    parsed = rotator.parse_warp_status(
        '{"status":"Connected","reason":{"NetworkDegraded":'
        '{"loss_percent":60.3,"rtt_ms":244}}}'
    )

    assert parsed["connected"] is True
    assert parsed["network"] == "NetworkDegraded"
    assert parsed["loss_percent"] == 60.3
    assert parsed["rtt_ms"] == 244
    assert rotator._warp_network_ok("NetworkHealthy") is True
    assert rotator._warp_network_ok("NetworkDegraded") is False


def test_warp_health_reports_connecting_as_not_connected(monkeypatch):
    """The old predicate accepted "Connecting" because it searched for a substring."""
    monkeypatch.setattr(rotator, "get_warp_bin", lambda: "warp-cli")
    monkeypatch.setattr(rotator.shutil, "which", lambda name: "/usr/bin/warp-cli")
    monkeypatch.setattr(
        rotator, "_quiet_run",
        lambda argv, timeout: (0, "Status update: Connecting\nReason: Validating proxy", 11.0),
    )
    monkeypatch.setattr(rotator, "_warp_status_cache", {"stamped_at": 0.0, "data": None})

    warp = rotator.warp_health(force=True)

    assert warp["available"] is True
    assert warp["reachable"] is True
    assert warp["connected"] is False
    assert warp["state"] == "Connecting"
    assert warp["error"] is None


def test_warp_health_surfaces_cli_transport_error(monkeypatch):
    monkeypatch.setattr(rotator, "get_warp_bin", lambda: "warp-cli")
    monkeypatch.setattr(rotator.shutil, "which", lambda name: "/usr/bin/warp-cli")
    monkeypatch.setattr(
        rotator, "_quiet_run",
        lambda argv, timeout: (1, "warp-svc is not running", 3.0),
    )
    monkeypatch.setattr(rotator, "_warp_status_cache", {"stamped_at": 0.0, "data": None})

    warp = rotator.warp_health(force=True)

    assert warp["reachable"] is False
    assert warp["connected"] is False
    assert "exited 1" in warp["error"]


def test_dependency_checks_all_pass_is_healthy(healthy_rotation):
    checks = rotator._dependency_checks(WARP_OK, NYM_OK, EGRESS_OK, PROBE_OK)
    assert {name: check["status"] for name, check in checks.items()} == {
        "warp_cli": "PASS",
        "warp_tunnel": "PASS",
        "warp_egress": "PASS",
        "nym_tunnel": "PASS",
        "rotation": "PASS",
        "health_probe": "PASS",
    }
    assert rotator._overall_health(checks, WARP_OK, NYM_OK) == ("healthy", [])


def test_warp_failure_alone_is_degraded_while_nym_carries_egress(healthy_rotation):
    warp_down = {**WARP_OK, "connected": False, "state": "Disconnected"}
    checks = rotator._dependency_checks(
        warp_down, NYM_OK, {"ip": None, "stale": False, "error": "no address"}, PROBE_OK,
    )

    assert checks["warp_tunnel"]["status"] == "FAIL"
    status, reasons = rotator._overall_health(checks, warp_down, NYM_OK)
    assert status == "degraded"
    assert any(reason.startswith("warp_tunnel:") for reason in reasons)


def test_both_tunnels_down_is_unhealthy(healthy_rotation):
    warp_down = {**WARP_OK, "connected": False, "state": "Disconnected"}
    nym_down = {**NYM_OK, "connected": False, "exit": None}
    checks = rotator._dependency_checks(
        warp_down, nym_down, {"ip": None, "stale": False, "error": "no address"}, PROBE_OK,
    )

    status, _ = rotator._overall_health(checks, warp_down, nym_down)
    assert status == "unhealthy"


def test_unstable_warp_network_is_a_warning_not_a_failure(healthy_rotation):
    warp_unstable = {**WARP_OK, "network": "unstable"}
    checks = rotator._dependency_checks(warp_unstable, NYM_OK, EGRESS_OK, PROBE_OK)

    assert checks["warp_tunnel"]["status"] == "WARN"
    assert rotator._overall_health(checks, warp_unstable, NYM_OK)[0] == "degraded"


def test_health_probe_streak_escalates_and_a_success_clears_it(monkeypatch):
    state = copy.deepcopy(rotator._health_probe_state)
    monkeypatch.setattr(rotator, "_health_probe_state", state)

    for _ in range(3):
        rotator._note_health_probe(
            ok=False, status_code=503, error="HTTP 503", server_error=True,
        )

    probe = rotator.health_probe_health()
    assert probe["consecutive_failures"] == 3
    assert probe["consecutive_server_errors"] == 3
    checks = rotator._dependency_checks(WARP_OK, NYM_OK, EGRESS_OK, probe)
    assert checks["health_probe"]["status"] == "FAIL"

    rotator._note_health_probe(ok=True, status_code=200, latency_ms=4.0)
    probe = rotator.health_probe_health()
    assert probe["consecutive_failures"] == 0
    assert probe["consecutive_server_errors"] == 0
    assert probe["ok_at"] is not None


def test_egress_health_returns_stale_cache_and_starts_one_refresh(monkeypatch):
    stale = {
        "stamped_at": time.monotonic() - 120.0,
        "ip": "5.6.7.8",
        "v6": None,
        "latency_ms": 8.0,
        "error": None,
    }
    monkeypatch.setattr(rotator, "_egress_probe_cache", stale)
    refreshes = []
    monkeypatch.setattr(rotator, "_refresh_egress_probe", lambda: refreshes.append(1))

    egress = rotator.egress_health()

    assert egress["ip"] == "5.6.7.8"
    assert egress["stale"] is True
    assert egress["age_seconds"] >= 100
    assert refreshes == [1]


# ---------------------------------------------------------------------------
# proxy: recent responses and composite status
# ---------------------------------------------------------------------------


def test_recent_response_summary_reports_the_live_window(monkeypatch):
    monkeypatch.setattr(server, "_recent_responses", server.deque(maxlen=20))
    entries = [
        {"status": 200, "ok": True, "path": "/v1/chat/completions", "model": "m"},
        {"status": 503, "ok": False, "path": "/v1/chat/completions", "model": "m"},
        {"status": 429, "ok": False, "path": "/v1/messages", "model": "m"},
    ]
    with server._recent_responses_lock:
        server._recent_responses.extend(entries)

    summary = server._recent_response_summary()

    assert summary["count"] == 3
    assert summary["success"] == 1
    assert summary["errors"] == 2
    assert summary["success_rate"] == pytest.approx(0.3333)
    assert summary["by_status"] == {"200": 1, "503": 1, "429": 1}
    assert summary["last"] == entries[-1]
    assert summary["last_error"] == entries[-1]
    assert summary["last_success"] == entries[0]


def test_response_route_box_is_visible_after_a_child_task():
    """BaseHTTPMiddleware runs the handler in a child task; plain contextvars do not
    propagate values back, so the handler mutates a shared box instead."""
    box = {"route": "direct", "model": None}
    token = server._response_context.set(box)

    async def child():
        server._note_response_route("session")
        server._note_response_model("m")

    async def parent():
        # create_task copies the context; this is the shape BaseHTTPMiddleware
        # uses, and the one where a ContextVar.set() inside the task is lost.
        await asyncio.create_task(child())

    try:
        asyncio.run(parent())
    finally:
        server._response_context.reset(token)

    assert box == {"route": "session", "model": "m"}


def test_session_status_counts_only_quota_walls_still_in_the_future(monkeypatch):
    now_ms = int((time.time() + 3600) * 1000)
    expired_ms = int((time.time() - 3600) * 1000)

    class FakeResponse:
        status_code = 200

        @staticmethod
        def json():
            return {
                "current": {"type": "retry", "action": {"reason": "free_tier_limit"}, "next": now_ms},
                "stale": {"type": "retry", "action": {"reason": "free_tier_limit"}, "next": expired_ms},
                "busy": {"type": "busy"},
            }

    monkeypatch.setattr(server, "SESSION_UPSTREAM_ENABLED", True)
    monkeypatch.setattr(server.zen_session, "SESSION_BASE", "http://127.0.0.1:3000")
    monkeypatch.setattr(server.cffi_requests, "get", lambda *args, **kwargs: FakeResponse())

    status = server._fetch_session_status()

    assert status["reachable"] is True
    assert status["retry"] == 2
    assert status["quota_walled"] == 1
    assert status["quota_retry_at"] is not None


def test_dependency_snapshot_does_not_let_legacy_current_ip_mask_failed_egress(monkeypatch):
    monkeypatch.setattr(server, "_direct_skip_until", 0.0)
    monkeypatch.setattr(server, "_last_upstream", {})
    monkeypatch.setattr(server, "_recent_responses", server.deque(maxlen=20))
    session = {
        "enabled": True, "reachable": True, "sessions": 1, "busy": 0,
        "retry": 0, "error_sessions": 0, "quota_walled": 0,
        "quota_retry_at": None, "latency_ms": 2.0,
        "checked_at": "2026-11-13T12:00:00+0000",
    }
    rotator_payload = {
        "status": "degraded",
        "warp": WARP_OK,
        "nym": NYM_OK,
        "egress": {
            "ip": None,
            "v6": None,
            "stale": False,
            "error": "no address returned through the configured egress",
        },
        "current_ip": "2001:db8::dead",
    }

    snapshot = server._dependency_health_snapshot(rotator_payload, session)

    assert snapshot["checks"]["warp"]["status"] == "FAIL"
    assert "no egress address" in snapshot["checks"]["warp"]["detail"]
    assert snapshot["dependencies"]["warp"]["exit_ip"] is None
    assert snapshot["dependencies"]["warp"]["legacy_current_ip"] == "2001:db8::dead"


def test_dependency_snapshot_accepts_an_ipv6_only_egress_measurement(monkeypatch):
    monkeypatch.setattr(server, "_direct_skip_until", 0.0)
    monkeypatch.setattr(server, "_last_upstream", {})
    monkeypatch.setattr(server, "_recent_responses", server.deque(maxlen=20))
    session = {
        "enabled": True, "reachable": True, "sessions": 1, "busy": 0,
        "retry": 0, "error_sessions": 0, "quota_walled": 0,
        "quota_retry_at": None, "latency_ms": 2.0,
        "checked_at": "2026-11-13T12:00:00+0000",
    }
    rotator_payload = {
        "status": "healthy",
        "warp": WARP_OK,
        "nym": NYM_OK,
        "egress": {"ip": None, "v6": "2001:db8::2", "stale": False},
        "current_ip": "2001:db8::dead",
    }

    snapshot = server._dependency_health_snapshot(rotator_payload, session)

    assert snapshot["checks"]["warp"]["status"] == "PASS"
    assert snapshot["dependencies"]["warp"]["exit_ip"] == "2001:db8::2"


def test_dependency_snapshot_names_each_requirement(monkeypatch):
    monkeypatch.setattr(server, "_direct_skip_until", 0.0)
    monkeypatch.setattr(server, "_last_upstream", {})
    monkeypatch.setattr(server, "_recent_responses", server.deque(maxlen=20))
    session = {
        "enabled": True,
        "base": "http://127.0.0.1:3000",
        "reachable": True,
        "sessions": 2,
        "busy": 0,
        "retry": 0,
        "error_sessions": 0,
        "quota_walled": 0,
        "quota_retry_at": None,
        "latency_ms": 3.0,
        "checked_at": "2026-11-13T12:00:00+0000",
        "last_ok_at": "2026-11-13T12:00:00+0000",
    }
    rotator_payload = {
        "status": "healthy",
        "warp": WARP_OK,
        "nym": NYM_OK,
        "egress": EGRESS_OK,
        "consecutive_failures": 0,
    }

    snapshot = server._dependency_health_snapshot(rotator_payload, session)

    assert snapshot["checks"]["rotator"]["status"] == "PASS"
    assert snapshot["checks"]["warp"]["status"] == "PASS"
    assert snapshot["checks"]["nym"]["status"] == "PASS"
    assert snapshot["checks"]["session"]["status"] == "PASS"
    assert snapshot["checks"]["direct"]["status"] == "SKIP"
    assert snapshot["checks"]["responses"]["status"] == "SKIP"
    assert snapshot["dependencies"]["warp"]["exit_ip"] == "5.6.7.8"
    assert snapshot["dependencies"]["nym"]["exit"] == "1.2.3.4"
    assert server._combine_health_status("healthy", snapshot["checks"])[0] == "healthy"


def test_combine_status_keeps_a_servable_proxy_out_of_unhealthy():
    servable = {
        "rotator": {"status": "PASS"},
        "warp": {"status": "FAIL"},
        "nym": {"status": "PASS"},
        "session": {"status": "PASS"},
        "direct": {"status": "PASS"},
        "responses": {"status": "PASS"},
    }
    assert server._combine_health_status("healthy", servable)[0] == "degraded"

    both_paths_down = {
        **servable,
        "session": {"status": "FAIL"},
        "direct": {"status": "WARN"},
    }
    assert server._combine_health_status("healthy", both_paths_down)[0] == "unhealthy"

    direct_walled_but_unflagged = {
        **servable,
        "session": {"status": "FAIL"},
        "warp": {"status": "FAIL"},
    }
    assert server._combine_health_status("healthy", direct_walled_but_unflagged)[0] == "unhealthy"

    no_models = {**servable, "models": {"status": "FAIL"}}
    assert server._combine_health_status("healthy", no_models)[0] == "unhealthy"

    warned = {**servable, "responses": {"status": "WARN"}}
    assert server._combine_health_status("healthy", warned)[0] == "degraded"


# ---------------------------------------------------------------------------
# diagnose: it must not bless an old or self-contradictory health payload
# ---------------------------------------------------------------------------


def _harness(health):
    harness = diagnose.Harness("http://127.0.0.1:8000", "http://127.0.0.1:3000")
    harness._health_cache = health
    return harness


def _health(**checks):
    required = {
        "rotator": {"status": "PASS", "detail": "reachable"},
        "warp": {"status": "PASS", "detail": "connected"},
        "nym": {"status": "PASS", "detail": "connected"},
        "session": {"status": "PASS", "detail": "reachable"},
        "direct": {"status": "SKIP", "detail": "no response yet"},
        "responses": {"status": "SKIP", "detail": "idle"},
        "models": {"status": "PASS", "detail": "1 model"},
        "database": {"status": "PASS", "detail": "connected"},
    }
    required.update(checks)
    return {
        "health_version": 2,
        "status": "healthy",
        "checks": required,
        "dependencies": {
            "warp": {**WARP_OK, "exit_ip": "5.6.7.8", "egress_stale": False, "egress_age_seconds": 1.0},
            "nym": NYM_OK,
            "session": {"enabled": True, "reachable": True, "sessions": 1, "busy": 0,
                        "quota_walled": 0, "quota_retry_at": None},
            "direct": {"skipped": False, "usable": True},
            "recent_responses": {"count": 2, "success": 2, "errors": 0,
                                 "success_rate": 1.0, "by_status": {"200": 2}},
        },
        "recent_responses": {"count": 2, "success": 2, "errors": 0,
                             "success_rate": 1.0, "by_status": {"200": 2}},
        "last_upstream": {"direct": {"ok": True, "status": 200}},
    }


def test_diagnose_rejects_old_health_schema():
    harness = _harness({"status": "healthy"})
    result = harness.check_health_schema()
    assert result.status == diagnose.FAIL
    assert "old health schema" in result.detail


def test_diagnose_requires_every_schema_v2_check():
    health = _health()
    del health["checks"]["warp"]
    result = _harness(health).check_health_schema()
    assert result.status == diagnose.FAIL
    assert "warp" in result.detail


def test_diagnose_rejects_healthy_status_with_a_failing_check(monkeypatch):
    harness = _harness(_health(database={"status": "FAIL", "detail": "gone"}))
    monkeypatch.setattr(harness, "detect_quota_wall", lambda: None)

    result = harness.check_health_status()

    assert result.status == diagnose.FAIL
    assert "status='healthy'" in result.detail


def test_diagnose_recent_responses_treats_quota_429_as_a_warning_not_a_proxy_failure():
    quota = _health()
    quota["recent_responses"] = {
        "count": 3, "success": 1, "errors": 2, "success_rate": 0.3333,
        "by_status": {"429": 2, "200": 1},
        "last": {"status": 429, "ok": False},
        "last_error": {"status": 429},
    }
    result = _harness(quota).check_recent_responses()
    assert result.status == diagnose.WARN

    broken = copy.deepcopy(quota)
    broken["recent_responses"].update({"by_status": {"503": 2, "200": 1}})
    result = _harness(broken).check_recent_responses()
    assert result.status == diagnose.FAIL


def test_diagnose_egress_without_an_age_is_not_current_evidence():
    health = _health()
    health["dependencies"]["warp"].pop("egress_age_seconds")
    result = _harness(health).check_egress_health()
    assert result.status == diagnose.WARN
    assert "freshness unknown" in result.detail
