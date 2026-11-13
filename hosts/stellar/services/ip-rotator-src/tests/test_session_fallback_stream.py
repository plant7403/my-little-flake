#!/usr/bin/env python3
"""The session fallback must not commit 200 before the session has answered.

`StreamingResponse` emits `http.response.start` before it iterates the body,
so handing it a generator that may still fail pins the status line at 200 no
matter what happens inside. When the session could not answer at all, the
client received a hollow 200 whose entire body was an in-band error frame
followed by `[DONE]` -- 121 bytes, zero tokens, and indistinguishable from
success to any client that gates on status alone. omp hit this and degraded
silently to a fallback model instead of surfacing an error.

The contract under test is the one the non-stream branch already documents:
return `None`, and every caller falls through to report the real upstream
error. Synthesising a 5xx here would make the two branches disagree about a
single fault.

Both ways of failing to produce content are covered, because they are
distinct paths through `event_stream` and only one of them raises:

  * `zen_session.stream` raises `SessionUnavailable` before yielding
  * the stream is accepted and then ends with nothing produced
"""

import sys
from pathlib import Path

import pytest

SRC_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SRC_DIR))

import server  # noqa: E402
import zen_session  # noqa: E402


PAYLOAD = {
    "model": "muse-spark-1.3-contributor-free",
    "messages": [{"role": "user", "content": "PONG"}],
    "max_tokens": 8,
    "stream": True,
}

MODEL = "muse-spark-1.3-contributor-free"


async def _drain(response):
    """Drain a response body into bytes, the way starlette would.

    `StreamingResponse` wraps a *sync* generator with `iterate_in_threadpool`,
    so `body_iterator` is an async generator even though the fallback builds
    its body synchronously.
    """
    if response is None:
        return None
    # The wire shapes yield `str` frames; starlette encodes them on the way out.
    chunks = [part async for part in response.body_iterator]
    return "".join(part if isinstance(part, str) else part.decode() for part in chunks)


@pytest.mark.asyncio
async def test_stream_session_unavailable_before_first_frame_returns_none(session_upstream):
    """A session that refuses outright must not produce a 200 at all."""
    session_upstream.raises = zen_session.SessionUnavailable("no finished assistant turn")

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), True, server.WIRE_CHAT)

    assert response is None, (
        "session fallback committed a response for a session that could not "
        "answer; the caller needs None so it can report the real upstream error"
    )
    assert ("stream", MODEL) in [(k, m) for k, m, _ in session_upstream.calls], (
        "the session path was never reached, so this proves nothing"
    )


@pytest.mark.asyncio
async def test_stream_ending_without_content_returns_none(session_upstream):
    """The accepted-but-empty stream: no exception, still no answer.

    This is the other way `produced` stays False, and it is the shape the
    121-byte hollow body was captured from.
    """
    session_upstream.chunks = []

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), True, server.WIRE_CHAT)

    assert response is None, (
        "a session stream that ended without producing content was reported as "
        "success; the caller needs None so it can report the real upstream error"
    )


@pytest.mark.asyncio
async def test_stream_with_content_still_serves_frames(session_upstream):
    """The fix must not swallow a session that answers normally."""
    session_upstream.chunks = ["PONG"]

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), True, server.WIRE_CHAT)

    assert response is not None, "a session that answered was dropped"
    assert response.status_code == 200

    body = await _drain(response)
    assert "PONG" in body, f"the answered content never reached the client: {body!r}"
    assert "data: [DONE]" in body, f"the SSE stream was never terminated: {body!r}"
    assert '"error"' not in body, f"a successful stream carried an error frame: {body!r}"


@pytest.mark.asyncio
async def test_no_hollow_200_error_body_is_ever_returned(session_upstream):
    """Guard the exact regression: 200 plus an error frame and nothing else.

    Asserted separately from the two cases above so the failure names itself.
    """
    session_upstream.raises = zen_session.SessionUnavailable("no finished assistant turn")

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), True, server.WIRE_CHAT)

    if response is not None:
        body = await _drain(response)
        assert not (
            body and '"error"' in body and "data: [DONE]" in body and "content" not in body
        ), f"regression: 200 with a hollow in-band error body, {body!r}"


@pytest.mark.asyncio
async def test_non_stream_session_unavailable_still_returns_none(session_upstream):
    """The two branches must keep agreeing about one fault."""
    session_upstream.raises = zen_session.SessionUnavailable("refused")

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), False, server.WIRE_CHAT)

    assert response is None, "the non-stream branch stopped reporting no-answer as None"


@pytest.mark.asyncio
async def test_non_stream_empty_reply_still_returns_none(session_upstream):
    """A reply with no words in it is not a completion, on either branch."""
    session_upstream.text = "   "

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), False, server.WIRE_CHAT)

    assert response is None, "whitespace-only reply was reported as a completion"


@pytest.mark.asyncio
@pytest.mark.parametrize("wire", [server.WIRE_ANTHROPIC, server.WIRE_RESPONSES])
@pytest.mark.parametrize("failure", ["raises", "empty"])
async def test_stream_failure_on_non_chat_wires_returns_none(session_upstream, wire, failure):
    """Anthropic/Responses open frames must not be the 'answer' the peek sees.

    Their `open()` is non-empty, so emitting it before the first text made the
    peek see a frame and commit 200 for a session that never answered.
    """
    if failure == "raises":
        session_upstream.raises = zen_session.SessionUnavailable("no finished assistant turn")
    else:
        session_upstream.chunks = []

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), True, wire)

    assert response is None, f"hollow 200 on the {wire} wire: {await _drain(response)!r}"


@pytest.mark.asyncio
@pytest.mark.parametrize("wire,opener", [
    (server.WIRE_ANTHROPIC, "event: message_start"),
    (server.WIRE_RESPONSES, "event: response.created"),
])
async def test_stream_with_content_on_non_chat_wires_opens_before_text(session_upstream, wire, opener):
    session_upstream.chunks = ["PONG"]

    response = await server.session_fallback_response(MODEL, dict(PAYLOAD), True, wire)

    assert response is not None and response.status_code == 200
    body = await _drain(response)
    assert body.startswith(opener), body[:80]
    assert body.index("PONG") > body.index(opener)