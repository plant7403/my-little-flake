"""The session is an LLM transport, not an agent.

Observed 2026-11-13: proxied requests ran opencode's own `build` agent, which executed
bash/skill/MCP tools on the host (`ls -la /home/inti`) and answered as itself, while the
caller's system prompt was flattened into the user text. omp then saw replies that
ignored its protocol, and the host saw commands nobody asked for.
"""

import sys
import threading
import time
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import server  # noqa: E402
import zen_session  # noqa: E402
from conftest import StubRequest  # noqa: E402
from test_quota_429_session_fallback import CHAT_BODY, quota_429  # noqa: E402


class _Resp:
    def __init__(self, body):
        self._body = body

    def json(self):
        return self._body


def _capture_post(monkeypatch):
    sent = {}

    def fake_post(path, payload=None, timeout=30.0, accept="application/json"):
        sent["path"], sent["body"] = path, payload
        return _Resp({"info": {"role": "assistant"}, "parts": []})

    monkeypatch.setattr(zen_session, "_post", fake_post)
    monkeypatch.setattr(zen_session, "_TOOLS_OFF", None)
    monkeypatch.setattr(zen_session.requests, "get", lambda *a, **k: _Resp(["bash", "read", "edit", "glob", "grep", "task"]))
    return sent


def test_session_message_disables_every_opencode_tool_and_carries_system(monkeypatch):
    sent = _capture_post(monkeypatch)

    zen_session._send("ses_1", "glm-5.3-flash-free", "hi", 5, "be brief")

    body = sent["body"]
    tools = body["tools"]
    assert tools["*"] is False, "MCP tools (wildcard) left on"
    assert tools["bash"] is False and tools["edit"] is False and tools["task"] is False, "exec/write tools left on"
    # read must stay on: disabling it hangs opencode's agent loop (measured)
    assert tools["read"] is True and tools["glob"] is True and tools["grep"] is True
    assert body["system"] == "be brief"
    assert body["parts"] == [{"type": "text", "text": "hi"}]


def test_session_message_without_system_sends_no_system_field(monkeypatch):
    sent = _capture_post(monkeypatch)

    zen_session._send("ses_1", "m", "hi", 5)

    assert "system" not in sent["body"]
    assert sent["body"]["tools"]["*"] is False, "tools must be off even without a system prompt"


def test_system_messages_leave_the_prompt_and_go_to_system():
    payload = {"messages": [
        {"role": "system", "content": "You are a coding agent."},
        {"role": "user", "content": "read the file"},
    ]}

    assert server._system_from_payload(payload) == "You are a coding agent."
    prompt = server._prompt_from_payload(payload, skip_system=True)
    assert prompt == "user: read the file"
    assert "coding agent" not in prompt


def test_anthropic_system_blocks_are_read():
    payload = {"system": [{"type": "text", "text": "A"}, {"type": "text", "text": "B"}],
               "messages": [{"role": "user", "content": "x"}]}

    assert server._system_from_payload(payload) == "A\n\nB"


def test_spent_free_allowance_fails_fast_as_a_quota_fault_instead_of_hanging(monkeypatch):
    # opencode parks a walled session in `retry` and holds the POST open until midnight.
    released = threading.Event()
    deleted = []

    def blocking_post(path, payload=None, timeout=30.0, accept="application/json"):
        released.wait(5)  # only deleting the row releases it, as on the real backend
        raise zen_session.SessionGone("session expired")

    walled = {"ses_1": {"type": "retry", "action": {"reason": "free_tier_limit"}}}
    monkeypatch.setattr(zen_session, "SESSION_WATCH_SECONDS", 0.01)
    monkeypatch.setattr(zen_session, "_post", blocking_post)
    monkeypatch.setattr(zen_session, "_TOOLS_OFF", {"*": False})
    monkeypatch.setattr(zen_session, "_delete_session", lambda sid: (deleted.append(sid), released.set()))
    monkeypatch.setattr(zen_session.requests, "get", lambda *a, **k: _Resp(walled))

    with pytest.raises(zen_session.SessionUnavailable) as exc:
        zen_session._send("ses_1", "glm-5.3-flash-free", "hi", 600)

    assert not isinstance(exc.value, zen_session.SessionGone)
    assert server._text_is_quota_fault(str(exc.value)), "the heal loop keys off the quota wording"
    assert deleted == ["ses_1"]


def test_busy_session_is_left_to_generate(monkeypatch):
    monkeypatch.setattr(zen_session, "SESSION_WATCH_SECONDS", 0.01)
    monkeypatch.setattr(zen_session, "_TOOLS_OFF", {"*": False})

    def slow_post(path, payload=None, timeout=30.0, accept="application/json"):
        time.sleep(0.1)
        return _Resp({"info": {"role": "assistant"}, "parts": []})

    monkeypatch.setattr(zen_session, "_post", slow_post)
    monkeypatch.setattr(zen_session.requests, "get", lambda *a, **k: _Resp({"ses_1": {"type": "busy"}}))

    zen_session._send("ses_1", "m", "hi", 600)  # must not raise

@pytest.mark.asyncio
async def test_system_prompt_reaches_the_session(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    body = dict(CHAT_BODY, messages=[{"role": "system", "content": "SYS"}, {"role": "user", "content": "hi"}])

    response = await server.chat_completions(StubRequest(body))

    assert response.status_code == 200
    assert session_upstream.systems == ["SYS"]


@pytest.mark.asyncio
async def test_session_failure_while_skipping_is_503_with_short_retry(stub_session, session_upstream, fresh_metrics):
    stub_session._response = quota_429()
    session_upstream.raises = zen_session.SessionUnavailable("hung")

    await server.chat_completions(StubRequest(dict(CHAT_BODY)))  # learns the direct path is walled
    second = await server.chat_completions(StubRequest(dict(CHAT_BODY)))

    assert second.status_code == 503
    assert int(second.headers["retry-after"]) <= 30, "a long Retry-After makes clients treat this as quota"
