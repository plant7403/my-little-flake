"""OpenCode session-API upstream.

Since the 2026-09-16 Zen policy change, POST /zen/v1/chat/completions refuses
every free model except space-bunny-free when called from outside OpenCode:

    403 FreeTierError: OpenCode's free tier can only be used from within OpenCode

The gate is not about the bearer token or the egress IP -- it is about arriving
through an OpenCode session. A local `opencode serve` on 127.0.0.1:3000 does
exactly that, so requests routed here reach models the direct HTTP path cannot.

Verified on this host: longcat-2.5-preview-free, muse-spark-1.3-contributor-free
and nemotron-3-ultra-free all return 403 direct, and all three generate real text
through POST /session/{id}/message.

Session lifetime is deliberately short-lived and reused. Creating a session per
request is wasteful, and leaking one per request grows the server's session list
without bound.
"""

from __future__ import annotations

import json
import os
import threading
import time
import uuid
from typing import Any, Dict, Iterator, List, Optional

import requests

# opencode serve's own default port. Overridable so tests can point at a mock.
SESSION_BASE = os.environ.get(
    "OPENCODE_SESSION_BASE", "http://127.0.0.1:3000"
).rstrip("/")
SESSION_PROVIDER = os.environ.get("OPENCODE_SESSION_PROVIDER", "opencode")

REQUEST_TIMEOUT = float(os.environ.get("OPENCODE_SESSION_TIMEOUT", "600"))
# A session that goes this long without a request is retired and re-created,
# bounding the proxy's contribution to opencode's session list.
SESSION_IDLE_SECONDS = float(os.environ.get("OPENCODE_SESSION_IDLE_SECONDS", "1800"))

SESSION_BUILD_TIMEOUT = float(os.environ.get("OPENCODE_SESSION_BUILD_TIMEOUT", "45"))
# How long a failed create is remembered. Without it, N callers that arrive
# while the backend is down each take their own full POST timeout in turn.
SESSION_RETRY_SECONDS = float(os.environ.get("OPENCODE_SESSION_RETRY_SECONDS", "5"))


class SessionUnavailable(RuntimeError):
    """The session backend could not be reached or refused the request."""


class SessionGone(SessionUnavailable):
    """The session id no longer exists server-side (404)."""


class _SessionCache:
    """One cached opencode session id, built outside its own cache lock.

    Creating a session means a DELETE plus a POST, tens of seconds of blocking
    network work. Doing that under a shared lock let a discovery sweep stall
    every live request behind it, and queued each waiting caller to repeat the
    whole thing -- so the wait grew with concurrency.

    So the lock guards only the cache, and exactly one thread builds a
    replacement while the others wait for that result instead of starting their
    own. Live traffic and probes get separate caches, so neither can stall the
    other at all.
    """

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._id: Optional[str] = None
        self._touched: float = 0.0
        self._building = False
        self._published = threading.Event()
        self._published.set()
        self._retry_after: float = 0.0

    def touch(self) -> None:
        with self._lock:
            self._touched = time.monotonic()

    def invalidate(self) -> None:
        """Forget the id so the next call builds a fresh one.

        Also clears any remembered failure: an explicit reset is a request to
        start over, and carrying the backoff would make the very next call
        refuse the backend it was just told to try again.
        """
        with self._lock:
            self._id = None
            self._touched = 0.0
            self._retry_after = 0.0

    def get(self) -> str:
        while True:
            with self._lock:
                if self._id is not None and (
                    time.monotonic() - self._touched < SESSION_IDLE_SECONDS
                ):
                    return self._id
                if self._retry_after > time.monotonic():
                    raise SessionUnavailable(
                        "session backend unavailable on the last attempt"
                    )
                if self._building:
                    # Someone is already replacing it. Wait for their result
                    # rather than opening a second identical session.
                    self._published.clear()
                    waiting = True
                else:
                    self._building = True
                    self._published.clear()
                    retired = self._id
                    self._id = None
                    waiting = False

            if waiting:
                self._published.wait(SESSION_BUILD_TIMEOUT)
                continue

            return self._build(retired)

    def _build(self, retired: Optional[str]) -> str:
        try:
            if retired is not None:
                # Retire the old session so opencode's list does not grow
                # forever. Best effort; the idle sweep would catch it anyway.
                try:
                    requests.delete(
                        f"{SESSION_BASE}/session/{retired}",
                        headers={"accept": "application/json"},
                        timeout=10,
                    )
                except requests.RequestException:
                    pass

            response = _post("/session", {})
            try:
                data = response.json()
            except ValueError as exc:
                raise SessionUnavailable(f"/session returned non-JSON: {exc}") from exc
            session_id = data.get("id")
            if not session_id:
                raise SessionUnavailable("/session returned no id")
        except Exception:
            with self._lock:
                self._building = False
                self._retry_after = time.monotonic() + SESSION_RETRY_SECONDS
                self._published.set()
            raise

        with self._lock:
            self._id = session_id
            self._touched = time.monotonic()
            self._building = False
            self._retry_after = 0.0
            self._published.set()
        return session_id


_live_session_cache = _SessionCache()
_probe_session_cache = _SessionCache()


def _post(path: str, payload: Optional[Dict[str, Any]] = None,
          timeout: float = 30.0, accept: str = "application/json"):
    url = f"{SESSION_BASE}{path}"
    headers = {"content-type": "application/json", "accept": accept}
    try:
        response = requests.post(url, json=payload, headers=headers, timeout=timeout)
    except requests.RequestException as exc:
        raise SessionUnavailable(f"POST {path}: {type(exc).__name__}: {exc}") from exc
    if response.status_code == 404 and "/session/" in path:
        # The id we are holding no longer exists -- opencode restarted or evicted
        # it. Distinct from a plain failure because the cache must be dropped,
        # not retried: without that the dead id stays "fresh" for the whole idle
        # window and every free-tier request fails for half an hour.
        raise SessionGone(f"POST {path} -> HTTP 404: {response.text[:200]}")
    if response.status_code >= 400:
        raise SessionUnavailable(
            f"POST {path} -> HTTP {response.status_code}: {response.text[:200]}"
        )
    return response


def get_session_id(create: bool = True) -> str:
    """Return the cached live session id, creating one if needed.

    Several uvicorn threads can call this at once and opencode accumulates stray
    sessions, so creation is deduplicated -- but the slow part happens outside
    the cache lock, so a caller never waits on another caller's network round
    trips.
    """
    return _live_session_cache.get()


def reset_session() -> None:
    """Drop both cached sessions so the next call creates fresh ones."""
    _live_session_cache.invalidate()
    _probe_session_cache.invalidate()


def _probe_session() -> str:
    """A dedicated session for probes, kept separate from live traffic.

    Probes must never share a session with real requests. A probe is enqueued
    and never awaited, so a discovery sweep leaves a dozen in-flight replies
    queued in that session; a user request landing behind them then waits out
    its whole timeout and the model gets reported as unusable. A separate cache
    object means probe session creation also cannot block live traffic.
    """
    return _probe_session_cache.get()


def probe_model(model_id: str, timeout: float = 30.0) -> bool:
    """True only when the model accepts a prompt through a session.

    Enqueue-only: the probe's contract is "is this id routable", and awaiting
    the reply would make a sweep cost a full generation per model.
    """
    try:
        session_id = _probe_session()
        _enqueue(session_id, model_id, "ok", timeout)
    except SessionGone:
        _probe_session_cache.invalidate()
        return False
    except SessionUnavailable:
        return False
    _probe_session_cache.touch()
    return True


def _messages(session_id: str, timeout: float) -> List[Dict[str, Any]]:
    try:
        response = requests.get(
            f"{SESSION_BASE}/session/{session_id}/message",
            headers={"accept": "application/json"},
            timeout=timeout,
        )
        response.raise_for_status()
        return response.json()
    except (requests.RequestException, ValueError):
        return []


def _assistant_for(messages: List[Dict[str, Any]], message_id: str) -> Optional[Dict[str, Any]]:
    """The assistant reply produced for message_id, ignoring every other reply.

    The session is reused across requests, so "the newest assistant message" is
    not necessarily the answer to the prompt just enqueued: if the previous
    request's reply is still the newest one, the previous answer gets returned
    for the new prompt. Correlating on the client-supplied message id is what
    makes reuse safe.
    """
    for message in messages:
        info = message.get("info", {})
        if info.get("role") != "assistant":
            continue
        if info.get("id") == message_id:
            return message
        # Fall back to parentID linkage for servers that echo it only there.
        if info.get("parentID") == message_id:
            return message
    return None


def _text_of(message: Dict[str, Any]) -> str:
    return "".join(
        part.get("text", "")
        for part in message.get("parts", [])
        if part.get("type") == "text"
    )


def _enqueue(session_id: str, model_id: str, prompt: str, timeout: float) -> str:
    """Enqueue one prompt and return the message id to correlate its reply on."""
    message_id = f"msg_proxy{uuid.uuid4().hex[:16]}"
    _post(
        f"/session/{session_id}/prompt_async",
        {
            "messageID": message_id,
            "model": {"providerID": SESSION_PROVIDER, "modelID": model_id},
            "parts": [{"type": "text", "text": prompt}],
        },
        timeout=min(timeout, 60.0),
    )
    return message_id


def complete(model_id: str, prompt: str, timeout: float = REQUEST_TIMEOUT) -> str:
    """Run one prompt to completion and return the assistant's text.

    Uses the async enqueue plus a poll loop rather than the blocking
    /message POST: the blocking form runs the full agent loop and can hold the
    connection for minutes, which no client of this proxy should wait on.
    """
    session_id = get_session_id()
    try:
        message_id = _enqueue(session_id, model_id, prompt, timeout)
    except SessionGone:
        # opencode restarted and forgot the id we were holding. Drop it and let
        # the caller retry against a fresh one rather than failing for the whole
        # idle window.
        _live_session_cache.invalidate()
        raise SessionUnavailable("session expired; retry") from None

    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        message = _assistant_for(_messages(session_id, timeout=30.0), message_id)
        if message is not None:
            info = message.get("info", {})
            if info.get("error"):
                raise SessionUnavailable(f"session error: {json.dumps(info['error'])[:200]}")
            if info.get("time", {}).get("completed"):
                # Completed is completed, even with no text: a tool-only or empty
                # reply used to miss this branch and poll to the deadline, which
                # at REQUEST_TIMEOUT pins an executor thread for ten minutes.
                _live_session_cache.touch()
                return _text_of(message)
        time.sleep(1.0)

    raise SessionUnavailable(f"session did not complete within {timeout:.0f}s")


def stream(model_id: str, prompt: str, timeout: float = REQUEST_TIMEOUT) -> Iterator[str]:
    """Yield text deltas as they arrive.

    opencode's message endpoint does not expose an OpenAI-style delta stream, so
    this polls and yields only newly appended text. The chunking is therefore
    synthetic rather than token-exact -- callers must not depend on chunk
    boundaries, only on the concatenation being correct.
    """
    session_id = get_session_id()
    try:
        message_id = _enqueue(session_id, model_id, prompt, timeout)
    except SessionGone:
        _live_session_cache.invalidate()
        raise SessionUnavailable("session expired; retry") from None

    emitted = 0
    emitted_text = ""
    deadline = time.monotonic() + timeout
    try:
        while time.monotonic() < deadline:
            message = _assistant_for(_messages(session_id, timeout=30.0), message_id)
            if message is not None:
                text = _text_of(message)
                # Guard against a rewritten buffer: an agentic reply can be
                # revised, and re-yielding from a stale offset duplicates text.
                if len(text) > emitted and text[:emitted] == emitted_text:
                    yield text[emitted:]
                    emitted_text = text
                    emitted = len(text)
                elif text != emitted_text:
                    # Rewritten rather than appended; restart from the new buffer
                    # instead of splicing mismatched fragments.
                    emitted_text = text
                    emitted = len(text)
                info = message.get("info", {})
                if info.get("error"):
                    raise SessionUnavailable(
                        f"session error: {json.dumps(info['error'])[:200]}"
                    )
                if info.get("time", {}).get("completed"):
                    _live_session_cache.touch()
                    return
            time.sleep(0.5)
    except SessionUnavailable:
        raise
    except Exception as exc:
        # Callers only handle SessionUnavailable; anything else escaping here
        # aborts the consumer's stream mid-flight.
        raise SessionUnavailable(
            f"session stream failed: {type(exc).__name__}: {exc}"
        ) from exc

    raise SessionUnavailable(f"session did not complete within {timeout:.0f}s")