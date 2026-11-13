"""While the direct path is known-unusable, requests go straight to the session.

Observed 2026-11-13: the direct path is walled upstream (and its WARP SOCKS egress is
unusable under nym), yet every request still paid one doomed direct attempt before the
session answered. The skip must not make the direct path permanent, and must not let a
hung session cost every request its wait.
"""

import sys
from pathlib import Path
from types import SimpleNamespace

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import server  # noqa: E402
import zen_session  # noqa: E402
from conftest import StubRequest  # noqa: E402
from test_quota_429_session_fallback import CHAT_BODY, quota_429  # noqa: E402


@pytest.mark.asyncio
async def test_after_a_direct_quota_429_next_request_skips_direct(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()

    first = await server.chat_completions(StubRequest(dict(CHAT_BODY)))
    direct_after_first = len(stub_session.calls)
    second = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert first.status_code == 200 and second.status_code == 200
    assert direct_after_first == 1
    assert len(stub_session.calls) == 1, "the second request still paid a doomed direct attempt"


@pytest.mark.asyncio
async def test_direct_is_retried_once_the_skip_expires(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    server._direct_skip_until = 0.0
    await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert len(stub_session.calls) == 2, "the direct path was never probed again"


@pytest.mark.asyncio
async def test_hung_session_is_not_retried_per_request_while_skipping(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionUnavailable("down")

    statuses = []
    for _ in range(3):
        statuses.append((await server.chat_completions(StubRequest(dict(CHAT_BODY)))).status_code)

    assert statuses == [429, 503, 503], "first reports the wall; the rest must fail promptly as retryable 503s, not a long 429"
    assert len(session_upstream.calls) == 1, "every request paid for another session wait"
    assert len(stub_session.calls) == 1, "requests kept retrying the direct path that is known walled"


def test_probe_cycle_that_measured_nothing_rotates_the_exit(monkeypatch):
    rotations = []
    monkeypatch.setattr(server, "NYM_ROTATE_ON_QUOTA", True)
    monkeypatch.setattr(server, "_resolve_probe_candidates", lambda: (["a-free", "b-free"], {}))
    monkeypatch.setattr(
        server, "confirm_models",
        lambda candidates, previous: SimpleNamespace(confirmed=[], refused={}, measured=[], unprobed={}),
    )
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: rotations.append(reason) or True)

    server.run_discovery_cycle()

    assert len(rotations) == 1


def test_probe_cycle_that_measured_something_leaves_the_exit_alone(monkeypatch):
    rotations = []
    monkeypatch.setattr(server, "NYM_ROTATE_ON_QUOTA", True)
    monkeypatch.setattr(server, "_resolve_probe_candidates", lambda: (["a-free"], {}))
    monkeypatch.setattr(
        server, "confirm_models",
        lambda candidates, previous: SimpleNamespace(
            confirmed=[{"id": "a-free"}], refused={}, measured=["a-free"], unprobed={}),
    )
    monkeypatch.setattr(server, "rotate_nym_exit", lambda reason: rotations.append(reason) or True)

    server.run_discovery_cycle()

    assert rotations == []
