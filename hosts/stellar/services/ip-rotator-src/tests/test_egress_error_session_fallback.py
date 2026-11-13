"""A direct request that raises must fall back to the session, not 503.

With the direct egress down (the WARP SOCKS listener gone, e.g. while another
VPN owns the routes) every direct post raises. The handlers used to retry the
dead egress and answer 503 after ~30s even though the session upstream, which
egresses on its own route, could answer. Observed 2026-11-13: proxy 503 while
`zen_session.complete` answered in 3.5s.
"""

import sys
from pathlib import Path

import pytest

SRC_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SRC_DIR))

import server  # noqa: E402
import zen_session  # noqa: E402
from conftest import StubRequest  # noqa: E402

MODEL = "glm-5.3-flash-free"
PAYLOAD = {"model": MODEL, "messages": [{"role": "user", "content": "PONG"}], "max_tokens": 8}


class DeadEgressSession:
    def post(self, *args, **kwargs):
        raise ConnectionError("Failed to connect to opencode.ai:443 over proxy 127.0.0.1")

    def close(self):
        return None


@pytest.fixture
def dead_egress():
    dead = DeadEgressSession()
    saved = (server.create_fresh_session, server._get_session)
    server.create_fresh_session = lambda *a, **k: dead
    server._get_session = lambda *a, **k: dead
    try:
        yield
    finally:
        server.create_fresh_session, server._get_session = saved


HANDLERS = [
    ("chat_completions", "PONG"),
    ("anthropic_messages", "PONG"),
    ("responses_endpoint", "PONG"),
]


@pytest.mark.asyncio
@pytest.mark.parametrize("handler,expected", HANDLERS)
async def test_dead_direct_egress_is_served_by_session(dead_egress, session_upstream, handler, expected):
    session_upstream.text = "PONG"

    response = await getattr(server, handler)(StubRequest(dict(PAYLOAD)))

    assert getattr(response, "status_code", 200) == 200, f"{handler} answered {response.status_code}, not the session's reply"
    assert ("complete", MODEL) in [(k, m) for k, m, _ in session_upstream.calls]
    assert expected in bytes(response.body).decode()


@pytest.mark.asyncio
async def test_dead_egress_and_dead_session_still_503(dead_egress, session_upstream):
    """The fallback must not turn a total outage into a success."""
    session_upstream.raises = zen_session.SessionUnavailable("refused")

    response = await server.chat_completions(StubRequest(dict(PAYLOAD)))

    assert response.status_code == 503


@pytest.mark.asyncio
async def test_failed_session_is_bounded_and_not_retried_per_request(dead_egress, session_upstream):
    """A hung session must cost one bounded wait, not one 600s thread per client retry."""
    session_upstream.raises = zen_session.SessionUnavailable("did not answer in time")

    for _ in range(3):
        response = await server.chat_completions(StubRequest(dict(PAYLOAD)))
        # the first request reports the outage (503); later ones fail promptly from the memo
        assert response.status_code in (503, 429)

    assert len(session_upstream.calls) == 1, "every retry paid for another session wait"
    assert session_upstream.timeouts == [server.QUOTA_FALLBACK_TIMEOUT_SECONDS]
