#!/usr/bin/env python3
"""Tool calls through the session fallback (chat wire).

The session backend answers in text only, so `session_fallback_response`
teaches the model a `<tool_call>` protocol in the system prompt and turns
valid blocks in the reply back into OpenAI `tool_calls`. A block that is not a
valid call for a declared tool must stay text: a call is never fabricated.
"""

import json
import sys
from pathlib import Path

import pytest

SRC_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(SRC_DIR))

import server  # noqa: E402
import zen_session  # noqa: E402

MODEL = "deepseek-v4.1-flash-free"
TOOLS = [{"type": "function", "function": {
    "name": "bash", "description": "run",
    "parameters": {"type": "object", "properties": {"command": {"type": "string"}},
                   "required": ["command"]}}}]
CALL = '<tool_call>{"name":"bash","arguments":{"command":"ls"}}</tool_call>'


def _payload(**extra):
    return {"model": MODEL, "messages": [{"role": "user", "content": "list files"}],
            "tools": TOOLS, **extra}


async def _drain(response):
    chunks = [part async for part in response.body_iterator]
    return "".join(p if isinstance(p, str) else p.decode() for p in chunks)


def _frames(body):
    return [json.loads(line[6:]) for line in body.splitlines()
            if line.startswith("data: ") and line != "data: [DONE]"]


@pytest.mark.asyncio
async def test_non_stream_reply_becomes_tool_call(session_upstream):
    session_upstream.text = CALL
    response = await server.session_fallback_response(MODEL, _payload(), False, server.WIRE_CHAT)

    choice = json.loads(response.body)["choices"][0]
    call = choice["message"]["tool_calls"][0]
    assert call["function"]["name"] == "bash"
    assert json.loads(call["function"]["arguments"]) == {"command": "ls"}
    assert choice["finish_reason"] == "tool_calls"
    assert choice["message"]["content"] is None
    assert "<tools>" in session_upstream.systems[0] and '"bash"' in session_upstream.systems[0]


@pytest.mark.asyncio
async def test_stream_reply_becomes_tool_call_frames(session_upstream):
    session_upstream.chunks = [CALL[:20], CALL[20:]]  # a call split across chunks
    response = await server.session_fallback_response(MODEL, _payload(stream=True), True, server.WIRE_CHAT)

    body = await _drain(response)
    frames = _frames(body)
    deltas = [c["delta"] for f in frames for c in f.get("choices", [])]
    assert deltas[0]["tool_calls"][0]["function"]["name"] == "bash"
    assert any(f.get("choices") and f["choices"][0].get("finish_reason") == "tool_calls" for f in frames)
    assert body.rstrip().endswith("data: [DONE]")


@pytest.mark.asyncio
@pytest.mark.parametrize("text", [
    '<tool_call>{"name":"rm_rf","arguments":{}}</tool_call>',   # undeclared tool
    '<tool_call>{"name":"bash","arguments":</tool_call>',        # not JSON
    '<tool_call>{"name":"bash","arguments":"ls"}</tool_call>',   # arguments not an object
])
async def test_invalid_call_stays_text(session_upstream, text):
    session_upstream.text = text
    response = await server.session_fallback_response(MODEL, _payload(), False, server.WIRE_CHAT)

    message = json.loads(response.body)["choices"][0]["message"]
    assert "tool_calls" not in message
    assert message["content"] == text


@pytest.mark.asyncio
async def test_tool_history_is_rendered_into_the_prompt(session_upstream):
    payload = _payload()
    payload["messages"] = [
        {"role": "user", "content": "list files"},
        {"role": "assistant", "content": None, "tool_calls": [
            {"id": "call_1", "type": "function",
             "function": {"name": "bash", "arguments": '{"command":"ls"}'}}]},
        {"role": "tool", "tool_call_id": "call_1", "content": "a.txt"},
    ]
    await server.session_fallback_response(MODEL, payload, False, server.WIRE_CHAT)

    prompt = session_upstream.calls[0][2]
    assert '<tool_call>{"name": "bash", "arguments": {"command": "ls"}}</tool_call>' in prompt
    assert "tool_result(call_1): a.txt" in prompt


@pytest.mark.asyncio
async def test_without_tools_nothing_changes(session_upstream):
    payload = _payload()
    del payload["tools"]
    session_upstream.text = CALL
    response = await server.session_fallback_response(MODEL, payload, False, server.WIRE_CHAT)

    message = json.loads(response.body)["choices"][0]["message"]
    assert session_upstream.systems[0] is None
    assert message["content"] == CALL and "tool_calls" not in message


@pytest.mark.asyncio
async def test_stream_session_unavailable_with_tools_returns_none(session_upstream):
    session_upstream.raises = zen_session.SessionUnavailable("down")
    assert await server.session_fallback_response(MODEL, _payload(stream=True), True, server.WIRE_CHAT) is None
