#!/usr/bin/env python3
"""The session fallback must report the turn's token usage, never a hardcoded 0.

omp tracks its context window from `usage`. The fallback used to answer every
request on every wire with zeros, so a session on `local-proxy/*` grew to 436,879
tokens before it was rolled over. opencode records real counts on the assistant
message; when it records none (about a quarter of free-model turns), the proxy
estimates chars/4 so the client still sees a non-zero, growing number.
"""

import json
import sys
from pathlib import Path

import pytest

SRC_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SRC_DIR))

import server  # noqa: E402

MODEL = "muse-spark-1.3-contributor-free"
PROMPT = "x" * 400  # 100 estimated prompt tokens


def _payload(stream):
    return {"model": MODEL, "messages": [{"role": "user", "content": PROMPT}], "stream": stream}


async def _drain(response):
    parts = [p async for p in response.body_iterator]
    return "".join(p if isinstance(p, str) else p.decode() for p in parts)


def _sse_json(body, event=None):
    """Parsed JSON payloads of every `data:` line (optionally of one `event:`)."""
    out, current = [], None
    for line in body.splitlines():
        if line.startswith("event: "):
            current = line[7:]
        elif line.startswith("data: ") and line != "data: [DONE]":
            if event is None or current == event:
                out.append(json.loads(line[6:]))
    return out


@pytest.mark.asyncio
async def test_chat_body_carries_reported_usage(session_upstream):
    session_upstream.usage = {"prompt": 120, "completion": 45}
    response = await server.session_fallback_response(MODEL, _payload(False), False, server.WIRE_CHAT)
    assert json.loads(response.body)["usage"] == {
        "prompt_tokens": 120, "completion_tokens": 45, "total_tokens": 165}


@pytest.mark.asyncio
async def test_chat_stream_ends_with_usage_chunk_before_done(session_upstream):
    session_upstream.usage = {"prompt": 120, "completion": 45}
    response = await server.session_fallback_response(MODEL, _payload(True), True, server.WIRE_CHAT)
    body = await _drain(response)
    usage_chunks = [c for c in _sse_json(body) if "usage" in c]
    assert usage_chunks and usage_chunks[-1]["usage"] == {
        "prompt_tokens": 120, "completion_tokens": 45, "total_tokens": 165}
    assert body.rstrip().endswith("data: [DONE]")


@pytest.mark.asyncio
async def test_anthropic_stream_message_delta_carries_usage(session_upstream):
    session_upstream.usage = {"prompt": 120, "completion": 45}
    response = await server.session_fallback_response(
        MODEL, _payload(True), True, server.WIRE_ANTHROPIC)
    delta = _sse_json(await _drain(response), "message_delta")[0]
    assert delta["usage"] == {"input_tokens": 120, "output_tokens": 45}


@pytest.mark.asyncio
async def test_responses_body_carries_usage(session_upstream):
    session_upstream.usage = {"prompt": 120, "completion": 45}
    response = await server.session_fallback_response(
        MODEL, _payload(False), False, server.WIRE_RESPONSES)
    assert json.loads(response.body)["usage"] == {
        "input_tokens": 120, "output_tokens": 45, "total_tokens": 165}


@pytest.mark.asyncio
@pytest.mark.parametrize("reported", [None, {"prompt": 0, "completion": 0}])
async def test_missing_or_zero_usage_is_estimated_not_zero(session_upstream, reported):
    session_upstream.usage = reported
    session_upstream.text = "y" * 80
    response = await server.session_fallback_response(MODEL, _payload(False), False, server.WIRE_CHAT)
    usage = json.loads(response.body)["usage"]
    assert usage["prompt_tokens"] == len(server._prompt_from_payload(_payload(False))) // 4
    assert usage["completion_tokens"] == 20
    assert usage["total_tokens"] == usage["prompt_tokens"] + usage["completion_tokens"]
