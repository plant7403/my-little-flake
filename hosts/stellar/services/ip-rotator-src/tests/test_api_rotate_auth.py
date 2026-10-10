"""Authentication test for s1s4: /api/rotate requires a valid credential.

s1s4's auth half ensures that an unauthenticated caller cannot trigger a WARP
egress rotation and plant a permanent false-success row in the sqlite
warp_quality table — which then skews avg_latency_ms at rotator.py:579-582.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import server  # noqa: E402
import pytest

from tests.conftest import StubRequest


@pytest.fixture(autouse=True)
def _reset_rotate_token(monkeypatch):
    """Configure a known token for the credential cases.

    Both halves matter. Deleting the env var alone left the module-level
    ``ROTATE_TOKEN`` at whatever the previous test left, so these cases were
    not actually exercising a configured deployment; and because
    ``ROTATE_TOKEN`` is read at import time, setting the env var here would
    not change it either. The module attribute is what the endpoint reads, so
    that is what gets set. ``test_unconfigured_token_fails_closed`` overrides
    it with "" to cover the unconfigured deployment separately.
    """
    monkeypatch.setattr(server, "ROTATE_TOKEN", "secret-token-12345", raising=False)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _make_presented(headers_none: bool = True) -> str:
    """Return the credential _rotate_presented_credential would extract."""
    if headers_none:
        return ""  # no header → presented = ""
    # header present with a random string
    return "secret-token-12345"


# ---------------------------------------------------------------------------
# Test 1: No credential → non-2xx AND rotate_egress never called
# ---------------------------------------------------------------------------
async def test_no_credential_rotations_not_started(fresh_metrics, monkeypatch):
    """Case 1: presenting no credential must reject and never call rotate_egress."""
    # Stub rotate_egress so we can assert it was never called
    called = False

    async def _stub_rotate_egress(reason: str) -> tuple:
        nonlocal called
        called = True
        return False, None

    monkeypatch.setattr(server, "rotate_egress", _stub_rotate_egress)

    # Present no credential (empty headers)
    req = StubRequest(None, headers={})
    # Drive the handler directly
    with pytest.raises(server.HTTPException) as exc_info:
        await server.manual_rotate(req)

    # Should have returned 401 Unauthorized
    assert exc_info.value.status_code == 401
    # rotate_egress must never have been called
    assert not called


# ---------------------------------------------------------------------------
# Test 2: Correct credential → 2xx (dashboard path still works)
# ---------------------------------------------------------------------------
async def test_correct_credential_allows_rotation(fresh_metrics, monkeypatch):
    """Case 2: presenting the correct credential yields 2xx and rotates."""
    called = False
    result = (True, "104.28.192.78")

    def _stub_rotate_egress(reason: str) -> tuple:
        # Synchronous on purpose: the endpoint calls this through
        # `asyncio.to_thread`, so a coroutine here would be returned to
        # `asyncio.to_thread` as a result rather than awaited, and unpacking
        # it would fail. The stub has to match the real function's signature.
        nonlocal called
        called = True
        return result

    monkeypatch.setattr(server, "rotate_egress", _stub_rotate_egress)

    # Present the correct credential via x-api-key header
    token = "secret-token-12345"
    monkeypatch.setenv("IP_ROTATOR_ROTATE_TOKEN", token)
    req = StubRequest(None, headers={"x-api-key": token})

    response = await server.manual_rotate(req)
    # FastAPI returns the dict directly; verify status is 2xx via the raise
    # pattern.  Because we bypassed the auth check (correct cred), the handler
    # proceeds to rotate_egress and returns the success dict.
    assert called
    # The response should contain the success payload
    assert isinstance(response, dict)


# ---------------------------------------------------------------------------
# Test 3: Wrong credential → rejected
# ---------------------------------------------------------------------------
async def test_wrong_credential_rejected(fresh_metrics, monkeypatch):
    """Case 3: presenting a wrong credential is rejected."""
    called = False

    async def _stub_rotate_egress(reason: str) -> tuple:
        nonlocal called
        called = True
        return False, None

    monkeypatch.setattr(server, "rotate_egress", _stub_rotate_egress)

    # Present a wrong credential
    req = StubRequest(None, headers={"x-api-key": "wrong-secret"})

    with pytest.raises(server.HTTPException) as exc_info:
        await server.manual_rotate(req)

    assert exc_info.value.status_code == 401
    assert not called  # rotate_egress must NOT have been called


# ---------------------------------------------------------------------------
# Test 4: Malformed/empty credential → rejected
# ---------------------------------------------------------------------------
async def test_malformed_empty_credential_rejected(fresh_metrics, monkeypatch):
    """Case 4: empty string, whitespace, or the sentinel ``public`` are rejected."""
    # Test a: empty header
    called = False
    async def _stub_rotate_egress(reason: str) -> tuple:
        nonlocal called
        called = True
        return False, None
    monkeypatch.setattr(server, "rotate_egress", _stub_rotate_egress)

    req = StubRequest(None, headers={})
    with pytest.raises(server.HTTPException) as exc_info:
        await server.manual_rotate(req)
    assert exc_info.value.status_code == 401
    assert not called

    # Test b: the sentinel "public"
    called = False
    monkeypatch.setattr(server, "rotate_egress", _stub_rotate_egress)
    req = StubRequest(None, headers={"x-api-key": "public"})
    with pytest.raises(server.HTTPException) as exc_info:
        await server.manual_rotate(req)
    assert exc_info.value.status_code == 401
    assert not called

    # Test c: whitespace-only header
    called = False
    monkeypatch.setattr(server, "rotate_egress", _stub_rotate_egress)
    req = StubRequest(None, headers={"x-api-key": "   "})
    with pytest.raises(server.HTTPException) as exc_info:
        await server.manual_rotate(req)
    assert exc_info.value.status_code == 401
    assert not called


# ---------------------------------------------------------------------------
# Test 5: the deployment-critical case -- no token configured at all
# ---------------------------------------------------------------------------
async def test_unconfigured_token_fails_closed(monkeypatch):
    """An UNCONFIGURED deployment must refuse, not serve an open endpoint.

    This is the case the other four miss. They all run with a token set, so
    they pass even when the guard is a no-op: with ``ROTATE_TOKEN == ""`` and
    an anonymous caller presenting ``""``, a bare equality check accepts. The
    proxy's systemd unit left ``IP_ROTATOR_ROTATE_TOKEN`` unset, so on this
    host the endpoint was open to every peer that could reach 0.0.0.0:8000.
    """
    monkeypatch.setattr(server, "ROTATE_TOKEN", "", raising=False)
    called = False

    def _stub(*args, **kwargs):
        nonlocal called
        called = True
        return (True, "1.2.3.4")

    monkeypatch.setattr(server, "rotate_egress", _stub)

    # 401, not 503: an unconfigured deployment must not advertise that fact to
    # an anonymous caller, and the two are indistinguishable from outside
    # anyway. What matters is that it is refused and that nothing ran.
    with pytest.raises(server.HTTPException) as exc_info:
        await server.manual_rotate(StubRequest(None, headers={}))
    assert exc_info.value.status_code == 401, (
        f"an unconfigured rotate endpoint must refuse, got "
        f"{exc_info.value.status_code}"
    )
    assert not called, "rotate_egress ran on an unconfigured endpoint"

    # And an explicitly empty credential is equally refused.
    called = False
    with pytest.raises(server.HTTPException) as exc_info:
        await server.manual_rotate(StubRequest(None, headers={"x-api-key": ""}))
    assert exc_info.value.status_code == 401
    assert not called, "rotate_egress ran for an empty presented credential"