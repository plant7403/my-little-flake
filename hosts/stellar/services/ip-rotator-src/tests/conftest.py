"""Shared fakes and fixtures for the ip-rotator regression suite.

Every test here drives a handler coroutine directly with the stubs below rather
than standing up a ``TestClient``. A real client would exercise FastAPI's
plumbing instead of the proxy's own accounting, which is what these tests are
about, and the suite has to run on the host where no upstream is reachable.

The stubs are fakes of *this fork's* call sites -- the handler's request
parameter and the ``curl_cffi`` session it posts through -- not of a library's
public API. Keep them that narrow.

Ported from the upstream checkout's ``tests/conftest.py`` (which deploys
nothing); the fork grew a session upstream, so ``zen_session`` gets its own
recording stub further down.
"""

import sys
from pathlib import Path

import pytest

# ``server`` imports ``zen_session``/``rotator``/``rate_limits`` from its own
# directory, so the parent has to be importable before the first import.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import server  # noqa: E402
import zen_session  # noqa: E402


class StubRequest:
    """Fake of the ``Request`` the handlers receive: the payload and its headers."""

    def __init__(self, payload, headers=None):
        self._payload = payload
        self.headers = headers if headers is not None else {}

    async def json(self):
        return self._payload


class StubResponse:
    """Fake of a ``curl_cffi`` response as ``stream_response`` and the handlers use it."""

    status_code = 200
    headers = {"content-type": "application/json"}

    def __init__(self, body=None):
        self._body = body if body is not None else {
            "id": "chatcmpl-stub",
            "object": "chat.completion",
            "created": 1700000000,
            "model": "space-bunny-free",
            "choices": [
                {"index": 0, "message": {"role": "assistant", "content": "ok"}, "finish_reason": "stop"}
            ],
            "usage": {
                "prompt_tokens": 100,
                "completion_tokens": 150,
                "total_tokens": 250,
                # The Anthropic-shaped handler reads the other spelling.
                "input_tokens": 100,
                "output_tokens": 150,
            },
        }

    def json(self):
        return self._body

    @property
    def text(self):
        return "{}"

    def close(self):
        return None

    def iter_lines(self):
        """Byte lines shaped like the SSE frames ``stream_response`` consumes.

        The first frame carries ``content`` so ``stream_response``'s emptiness
        check is satisfied and the buffer loop breaks instead of draining.
        """
        return iter(
            [
                b'data: {"choices":[{"delta":{"content":"ok"}}]}',
                b'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}',
                b"",
            ]
        )


class StubSession:
    """Fake of the ``curl_cffi`` session a handler posts through."""

    def __init__(self, response=None):
        self._response = response if response is not None else StubResponse()
        self.calls = []

    def post(self, *args, **kwargs):
        self.calls.append((args, kwargs))
        return self._response

    def close(self):
        return None


class StubSessionUpstream:
    """Fake of the opencode-session upstream the fallback path drives.

    ``complete``/``stream`` are the only two entry points
    ``server.session_fallback_response`` uses. Recording the calls is what lets
    a test assert the fallback was reached at all -- which is the whole
    question several regressions turn on.
    """

    def __init__(self, text="ok", chunks=None, raises=None):
        self.text = text
        self.chunks = chunks if chunks is not None else ["ok"]
        self.raises = raises
        self.calls = []
        self.timeouts = []
        self.systems = []
        # {"prompt": n, "completion": n} as opencode would report; None = no tokens object.
        self.usage = None

    def _reply(self, text):
        reply = zen_session.Reply(text)
        reply.usage = self.usage
        return reply

    def complete(self, model_name, prompt, timeout=None, system=None):
        self.systems.append(system)
        self.calls.append(("complete", model_name, prompt))
        self.timeouts.append(timeout)
        if self.raises is not None:
            raise self.raises
        return self._reply(self.text)

    def stream(self, model_name, prompt, timeout=None, system=None):
        self.systems.append(system)
        # Deliberately not a generator function. The call has to be recorded
        # the moment the caller asks for a stream, not when the body is first
        # iterated: a test that only asks "was the session path taken" never
        # iterates, and a lazily-recorded call reads as "not called".
        self.calls.append(("stream", model_name, prompt))
        self.timeouts.append(timeout)
        if self.raises is not None:
            raise self.raises
        return iter([self._reply(c) for c in self.chunks])


@pytest.fixture(autouse=True)
def clean_quota_memo():
    """The quota-exhaustion memo (and the wall's reopen time) is process-global;
    a test that leaves a model in it would silently disable the session
    fallback for every later test, and three of them raise the account wall."""
    server._quota_exhausted.clear()
    server._quota_retry_epoch = 0.0
    server._session_quota_fault_at = None
    server._direct_skip_until = 0.0
    server._heal_last_success = -1e9
    yield
    server._quota_exhausted.clear()
    server._quota_retry_epoch = 0.0
    server._session_quota_fault_at = None
    server._direct_skip_until = 0.0
    server._heal_last_success = -1e9


@pytest.fixture(autouse=True)
def nym_down(monkeypatch):
    """The direct-path skip reads the host's NymVPN state; tests must not depend on it."""
    monkeypatch.setattr(server, "nym_health", lambda: {"connected": False})


@pytest.fixture(scope="session", autouse=True)
def test_database():
    """Create the SQLite schema once, in the path ``METRICS_DB_PATH`` points at.

    The suite runs on the host, where the default ``/app/data/metrics.db`` does
    not exist and may not be writable; lease acquisition would raise
    ``sqlite3.OperationalError`` from ``_get_conn``.
    """
    server.DB_FILE.parent.mkdir(parents=True, exist_ok=True)
    server.init_db()
    yield


@pytest.fixture(scope="session", autouse=True)
def single_attempt_retries():
    """Pin ``MAX_RETRIES_ON_429`` to one attempt for the duration of the session.

    On the shipped default of 8, a stub that raises inside the retry loop sleeps
    ``INITIAL_BACKOFF`` doubling to ``BACKOFF_CAP``, so one failing case takes
    minutes instead of milliseconds. None of these tests exercise retry
    behaviour.
    """
    original = server.MAX_RETRIES_ON_429
    server.MAX_RETRIES_ON_429 = 1
    yield
    server.MAX_RETRIES_ON_429 = original


@pytest.fixture
def fresh_metrics():
    """Hand back the shared counters zeroed, restoring them afterwards.

    ``server.metrics`` is mutated in place by the handlers, so the save/restore
    has to write through to the same dict object.
    """
    saved = dict(server.metrics)
    server.metrics["total_requests"] = 0
    server.metrics["successful_requests"] = 0
    try:
        yield server.metrics
    finally:
        server.metrics.update(saved)


@pytest.fixture
def stub_session():
    """Replace both real ``curl_cffi`` session factories with one recording stub.

    Handlers pick between ``create_fresh_session`` (stream) and ``_get_session``
    (non-stream); patching only one would still build a live session on the
    other path.
    """
    session = StubSession()

    def factory(*_args, **_kwargs):
        return session

    original_fresh = server.create_fresh_session
    original_pooled = server._get_session
    server.create_fresh_session = factory
    server._get_session = factory
    try:
        yield session
    finally:
        server.create_fresh_session = original_fresh
        server._get_session = original_pooled


@pytest.fixture
def session_upstream():
    """Replace the opencode-session transport with a recording stub.

    Yields the stub; set ``stub.raises`` to make it fail, and
    ``stub.chunks``/``stub.text`` to control what it answers. Restores both
    entry points afterwards so one test cannot leak into the next.
    """
    stub = StubSessionUpstream()
    original_complete = zen_session.complete
    original_stream = zen_session.stream
    zen_session.complete = stub.complete
    zen_session.stream = stub.stream
    try:
        yield stub
    finally:
        zen_session.complete = original_complete
        zen_session.stream = original_stream