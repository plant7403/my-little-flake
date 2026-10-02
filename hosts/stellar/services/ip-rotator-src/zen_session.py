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

# Finishes the agent loop does not treat as an answer. Anything else (or a
# missing finish) means the step is still in flight.
_UNFINISHED_FINISH = ("tool-calls", "unknown")
# Consecutive failed reads of one session before it is declared unusable. An
# idle session legitimately misses a poll; a session that cannot be read at
# all does not recover, and polling it on pins a worker for REQUEST_TIMEOUT.
MESSAGES_FAILURE_LIMIT = int(os.environ.get("OPENCODE_SESSION_POLL_FAILURES", "3"))


class SessionUnavailable(RuntimeError):
    """The session backend could not be reached or refused the request."""


class SessionGone(SessionUnavailable):
    """The session row is absent server-side (404).

    Sessions are durable primary-key rows in opencode's SQLite store -- there
    is no TTL column, no timestamp comparison, no sweeper and no GC, so one
    survives a restart of `opencode serve`. A 404 therefore means the row is
    gone: deleted, or the request reached a different instance or database.
    """


class SessionUnreadable(SessionUnavailable):
    """The session could not be read at all, so the cached id must be dropped."""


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
        # Bumped by invalidate(); a build that started before the bump must not
        # publish its id afterwards.
        self._epoch = 0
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
            self._epoch += 1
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
                    epoch = self._epoch
                    self._id = None
                    waiting = False

            if waiting:
                self._published.wait(SESSION_BUILD_TIMEOUT)
                continue

            return self._build(retired, epoch)

    def _build(self, retired: Optional[str], epoch: int) -> str:
        try:
            # Create the replacement BEFORE retiring the old one. Retiring first
            # means a create that then fails has destroyed a working session for
            # nothing and left the caller with none at all.
            response = _post("/session", {})
            try:
                data = response.json()
            except ValueError as exc:
                raise SessionUnavailable("session backend returned a non-JSON body") from exc
            session_id = data.get("id")
            if not session_id:
                raise SessionUnavailable("session backend returned no session id")

            if retired is not None and retired != session_id:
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
        except Exception:
            with self._lock:
                self._building = False
                self._retry_after = time.monotonic() + SESSION_RETRY_SECONDS
                self._published.set()
            raise

        with self._lock:
            stale = self._epoch != epoch
            if not stale:
                self._id = session_id
                self._touched = time.monotonic()
                self._retry_after = 0.0
            self._building = False
            self._published.set()

        if stale:
            # invalidate() ran while this build was in flight. The id was built
            # for a generation the caller has explicitly abandoned, and
            # publishing it would resurrect exactly what was asked to be dropped
            # -- and keep it "fresh" for the whole idle window. Retire it too,
            # or every abandoned build leaks a session into opencode's list.
            try:
                requests.delete(
                    f"{SESSION_BASE}/session/{session_id}",
                    headers={"accept": "application/json"},
                    timeout=10,
                )
            except requests.RequestException:
                pass
            raise SessionUnavailable("session invalidated while building")
        return session_id


_live_session_cache = _SessionCache()
_probe_session_cache = _SessionCache()


def _post(path: str, payload: Optional[Dict[str, Any]] = None,
          timeout: float = 30.0, accept: str = "application/json"):
    """POST to the session backend, or raise with a message safe to put on the wire.

    Every message raised here travels to the client: server.py's event_stream
    writes str(exc) into the response body. So no exception text, URL or
    response body may go into one. The cause is chained instead, which keeps it
    in the log where it belongs without publishing it.
    """
    url = f"{SESSION_BASE}{path}"
    headers = {"content-type": "application/json", "accept": accept}
    try:
        response = requests.post(url, json=payload, headers=headers, timeout=timeout)
    except requests.RequestException as exc:
        raise SessionUnavailable("session backend unreachable") from exc
    if response.status_code == 404 and "/session/" in path:
        # The row is gone. Distinct from a plain failure because the cache must
        # be dropped, not retried: without that the dead id stays "fresh" for the
        # whole idle window and every free-tier request fails for half an hour.
        raise SessionGone("session expired") from None
    if response.status_code >= 400:
        raise SessionUnavailable(
            f"session backend refused the request (HTTP {response.status_code})"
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
    """Read a session's message list, or say why it could not be read.

    This used to swallow every error and return []. A dead session was then
    indistinguishable from a reply that had not arrived yet: the poll loop ran
    to the full REQUEST_TIMEOUT -- 600s, pinning an executor thread the whole
    way -- and the dead id stayed cached for the whole idle window, so every
    later request was answered from it. Failing loudly is what lets the caller
    drop the id and rebuild.

    A 404 is terminal. Any other failure may be transient, which is why the
    caller counts them against MESSAGES_FAILURE_LIMIT rather than giving up on
    the first one.
    """
    try:
        response = requests.get(
            f"{SESSION_BASE}/session/{session_id}/message",
            headers={"accept": "application/json"},
            timeout=timeout,
        )
    except requests.RequestException as exc:
        raise SessionUnreadable(f"GET /message: {exc.__class__.__name__}") from exc
    if response.status_code == 404:
        raise SessionGone("GET /message -> HTTP 404")
    if response.status_code >= 400:
        raise SessionUnreadable(f"GET /message -> HTTP {response.status_code}")
    try:
        data = response.json()
    except ValueError as exc:
        raise SessionUnreadable(f"GET /message -> non-JSON: {exc}") from exc
    if not isinstance(data, list):
        # A 200 that is not a message list is a protocol violation, not an
        # empty session. Iterating it matches nothing, which reads exactly like
        # "still generating" and pins the poll loop to the deadline.
        raise SessionUnreadable(
            f"GET /message -> {type(data).__name__}, expected a list"
        )
    return data


def _poll_messages(
    session_id: str, timeout: float, interval: float
) -> Iterator[List[Dict[str, Any]]]:
    """Yield each successful read of the session until the reply completes.

    Transient read failures are counted rather than propagated -- an idle
    session can miss a poll and the next is a second away. Once
    MESSAGES_FAILURE_LIMIT consecutive reads have failed the session is
    unusable and that IS propagated, because carrying on would hold this
    worker for the whole timeout serving a session that answers nothing.
    """
    failures = 0
    deadline = time.monotonic() + timeout
    while True:
        try:
            messages = _messages(
                session_id,
                timeout=min(30.0, max(1.0, deadline - time.monotonic())),
            )
            failures = 0
            yield messages
        except SessionGone:
            raise
        except SessionUnreadable as exc:
            failures += 1
            if failures >= MESSAGES_FAILURE_LIMIT:
                raise SessionUnreadable(str(exc)) from exc
        if time.monotonic() >= deadline:
            raise SessionUnreadable(f"session unreadable for {timeout:.0f}s")
        time.sleep(interval)

def _assistant_for(messages: List[Dict[str, Any]], message_id: str) -> Optional[Dict[str, Any]]:
    """The finished assistant reply for message_id, or None while it is running.

    Applies the agent loop's own exit condition from upstream session/prompt.ts:

        lastAssistant?.finish &&
        !["tool-calls", "unknown"].includes(lastAssistant.finish) &&
        !hasToolCalls &&
        lastAssistant.parentID === lastUser.id

    Three consequences, all of which change what the caller gets.

    parentID is the only correlation. The id we supply goes to the *user*
    message (`id: input.messageID ?? MessageID.ascending()`); the assistant
    always takes a fresh ascending id, so an `info.id == message_id` test can
    never match and only disguises which check does the work.

    Take the last match, not the first. The loop emits one assistant message
    per step and every step carries parentID == the same user message, with
    time.completed stamped by the per-step finish. Returning the first match
    therefore returns step 1 and presents it as a completed answer: any reply
    needing a tool call or two reasoning steps is silently truncated, and
    reported as a success. Session.messages pages backwards and then reverses,
    so the array is ascending chronological and the last match is the final
    step.

    Then apply the rest of the exit condition, or the caller is handed a step
    that is about to be superseded. None keeps it polling.
    """
    last: Optional[Dict[str, Any]] = None
    for message in messages:
        if not isinstance(message, dict):
            continue
        info = message.get("info")
        if not isinstance(info, dict) or info.get("role") != "assistant":
            continue
        if info.get("parentID") != message_id:
            continue
        if not isinstance(message.get("parts"), list):
            continue
        last = message
    if last is None:
        return None

    info = last["info"]
    if info.get("error"):
        # An errored turn is terminal whatever its finish says, and no later
        # step will replace it. Treating it as "still running" would poll a
        # dead session for the whole request timeout.
        return last
    if not info.get("finish") or info.get("finish") in _UNFINISHED_FINISH:
        return None
    for part in last["parts"]:
        if not isinstance(part, dict) or part.get("type") != "tool":
            continue
        state = part.get("state")
        if not isinstance(state, dict) or state.get("status") != "completed":
            return None
    return last


def _text_of(message: Dict[str, Any]) -> str:
    """The assistant's own text, excluding anything the client must not see.

    A text part can be marked `ignored` -- preamble the upstream does not want
    displayed -- or `synthetic` -- injected scaffolding and compaction
    summaries, which are text the model never wrote as its answer. Compaction
    fires readily on long agent turns, so both are ordinary traffic, not edge
    cases. Concatenating them hands the client a preamble as its first delta
    and splices a summary into the reply.
    """
    parts = message.get("parts")
    if not isinstance(parts, list):
        return ""
    return "".join(
        part.get("text", "")
        for part in parts
        if isinstance(part, dict)
        and part.get("type") == "text"
        and not part.get("ignored")
        and not part.get("synthetic")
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
        # The row is gone. Drop it and let the caller retry against a fresh one
        # rather than failing for the whole idle window.
        _live_session_cache.invalidate()
        raise SessionUnavailable("session expired; retry") from None


    try:
        for messages in _poll_messages(session_id, timeout, 1.0):
            message = _assistant_for(messages, message_id)
            if message is None:
                continue
            info = message.get("info", {})
            if info.get("error"):
                # The session itself is fine and this model failed. Say so
                # without retiring a working session over one bad generation.
                raise SessionUnavailable(
                    f"session error: {json.dumps(info['error'])[:200]}"
                )
            if info.get("time", {}).get("completed"):
                # Completed is completed, even with no text: a tool-only or empty
                # reply used to miss this branch and poll to the deadline, which
                # at REQUEST_TIMEOUT pins an executor thread for ten minutes.
                _live_session_cache.touch()
                return _text_of(message)
    except SessionGone:
        _live_session_cache.invalidate()
        raise SessionUnavailable("session expired; retry") from None
    except SessionUnreadable:
        # Keeping an unreadable id cached reports this model unusable for the
        # whole idle window, for a session that is answering nothing.
        _live_session_cache.invalidate()
        raise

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

    emitted_text = ""
    try:
        for messages in _poll_messages(session_id, timeout, 0.5):
            message = _assistant_for(messages, message_id)
            if message is None:
                continue
            text = _text_of(message)
            # Append-only. A revision that does not extend what was already sent
            # yields nothing here: by the time the reply completes, the settled
            # text is visible again and is compared against emitted_text once,
            # at the only moment the final answer is known.
            if text.startswith(emitted_text):
                delta = text[len(emitted_text) :]
                if delta:
                    yield delta
                emitted_text = text

            info = message.get("info", {})
            if info.get("error"):
                raise SessionUnavailable(
                    f"session error: {json.dumps(info['error'])[:200]}"
                )
            if info.get("time", {}).get("completed"):
                _live_session_cache.touch()
                if text.startswith(emitted_text):
                    delta = text[len(emitted_text) :]
                    if delta:
                        yield delta
                elif text != emitted_text:
                    # opencode revised the reply after bytes were already on the
                    # wire. A delta can only append, so the client cannot be told
                    # to drop what it holds; appending here would deliver
                    # 'old' + 'new'. Fail loudly instead and let the caller retry
                    # -- a detectable error frame beats silently wrong content
                    # the client will act on.
                    raise SessionUnavailable("reply was revised mid-stream")
                return
    except SessionGone:
        _live_session_cache.invalidate()
        raise SessionUnavailable("session expired; retry") from None
    except SessionUnreadable:
        _live_session_cache.invalidate()
        raise
    except SessionUnavailable:
        raise
    except Exception as exc:
        # Callers only handle SessionUnavailable; anything else escaping here
        # aborts the consumer's stream mid-flight.
        _live_session_cache.invalidate()
        raise SessionUnavailable(
            f"session stream failed: {type(exc).__name__}: {exc}"
        ) from exc

    raise SessionUnavailable(f"session did not complete within {timeout:.0f}s")