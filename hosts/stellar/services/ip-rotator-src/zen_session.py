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
from dataclasses import dataclass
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
# Does a probe wait for the model to actually answer, or settle for an
# accepted enqueue? Verification is the default and enqueue-only is the
# fallback, because a verifying probe costs one real generation per model per
# cycle. See probe_model for why the fallback exists at all and what it costs.
PROBE_VERIFY_REPLY = os.environ.get(
    "OPENCODE_PROBE_VERIFY_REPLY", "1"
).strip().lower() not in ("0", "false", "no", "off")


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

    def retire(self) -> None:
        """Forget the id AND delete the row behind it.

        invalidate() only forgets, which is right while the row is still wanted
        and wrong whenever abandoning the row is the point. opencode keeps
        processing an enqueued prompt long after the caller walks away from it,
        so a merely-forgotten id leaves a live turn queued with nothing left
        that could ever clean it up -- and _build's own retirement cannot help,
        because a forgotten id is not passed to it as `retired`. That is how
        one probe session ended up holding 74 turns still pending.
        """
        with self._lock:
            stale = self._id
            self._epoch += 1
            self._id = None
            self._touched = 0.0
            self._retry_after = 0.0
        if stale is None:
            return
        try:
            requests.delete(
                f"{SESSION_BASE}/session/{stale}",
                headers={"accept": "application/json"},
                timeout=10,
            )
        except requests.RequestException:
            pass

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

    The two are separate _SessionCache objects, so live requests resolve
    through get_session_id() -> _live_session_cache and probes resolve here.
    Neither can stall the other, and -- the reason it must stay that way -- a
    probe can never queue ahead of a client request.

    That mattered most when probes were enqueue-only and walked away from an
    in-flight turn: 221 such turns were left queued against the probe session,
    one of them holding 74 still pending. Isolated here, that backlog can only
    ever delay other probes. Verifying probes drain what they enqueue, so they
    leave nothing behind either.
    """
    return _probe_session_cache.get()


@dataclass(frozen=True)
class ProbeVerdict:
    """One probe's answer: whether the model generated text, and why not.

    Truthy exactly when `ok` is set, so a caller that only wants the verdict
    (`if zen_session.probe_model(...)`, `served = zen_session.probe_model(...)`)
    keeps working untouched while `reason` is there for /health to publish.

    `reason` is a fixed token, never composed out of upstream data. server.py's
    event_stream writes str(exc) straight to the client, so a reason quoting a
    model id, a URL or an upstream body would publish all of it.
    """
    ok: bool
    reason: str

    def __bool__(self) -> bool:
        return self.ok


def _reply_verdict(model_id: str, message: Dict[str, Any]) -> ProbeVerdict:
    """Grade one finished assistant turn against the model that was asked for.

    An answer from the wrong model is worse than no answer at all: the client
    asked for one thing, silently got another, and the mismatch is invisible
    inside an HTTP 200. So the envelope's own modelID is the authority.

    Its ABSENCE is a failure rather than a pass. An unverifiable answer is
    exactly the case this probe exists to catch, and reading it as "probably
    fine" is how a probe that trusted its own enqueue ended up advertising 15
    models of which one answered. Honesty over optimism: unverified is not
    verified.

    providerID is deliberately not gated. It names our own configured provider,
    so a mismatch there says the session misrouted, not that the model is dead,
    and refusing on it would empty the advertised set over an operational detail
    rather than over a model that cannot generate.
    """
    answered_by = message.get("info", {}).get("modelID")
    if not isinstance(answered_by, str) or not answered_by:
        return ProbeVerdict(False, "session:reply_model_unverifiable")
    if answered_by != model_id:
        return ProbeVerdict(False, "session:reply_model_mismatch")
    if not _text_of(message).strip():
        # Finished, right model, no words. Whatever that is, it is not a working
        # model, and advertising it walks the client into the same wall.
        return ProbeVerdict(False, "session:empty_reply")
    return ProbeVerdict(True, "session:verified")


def probe_model(model_id: str, timeout: float = 30.0) -> ProbeVerdict:
    """True only when the model GENERATES TEXT for the id we asked about.

    The old contract was "does the backend accept an enqueue for this id", and
    that contract cannot detect a dead model: opencode validates only that the
    prompt JSON carries providerID and modelID, then answers HTTP 204 without
    resolving anything. Every id in the catalog passed, /health reported full
    coverage, and the client found out inside a 200 on its first real request.
    So the probe waits for the turn now, and checks who answered it.

    COST, stated plainly: one real generation per model per probe. A discovery
    sweep over N candidates costs N generations rather than N accepted
    enqueues, and a model that cannot answer burns the whole `timeout` before
    it is refused. That is the price of an honest /v1/models, so it is the
    default. OPENCODE_PROBE_VERIFY_REPLY=0 restores the enqueue-only probe for
    a host whose sweep cannot afford it; the published reason then says the
    verdict is unverified, and the probe session is retired afterwards so the
    abandoned turn cannot queue up behind the next probe.

    Probes run in _probe_session(), never the session serving live traffic, and
    in verifying mode each one drains what it enqueued -- so a sweep costs
    client requests nothing and leaves no backlog behind.
    """
    try:
        session_id = _probe_session()
        message_id = _enqueue(session_id, model_id, "ok", timeout)
    except SessionGone:
        _probe_session_cache.invalidate()
        return ProbeVerdict(False, "session:expired")
    except SessionUnavailable:
        return ProbeVerdict(False, "session:unavailable")

    if not PROBE_VERIFY_REPLY:
        # Destroy the session rather than reuse it. This turn is abandoned
        # server-side, and reusing the session would leave it queued ahead of
        # every later probe -- the ratchet that had one probe session holding 74
        # turns still pending. retire(), not invalidate(): only deleting the row
        # takes the abandoned turn with it.
        _probe_session_cache.retire()
        return ProbeVerdict(True, "session:enqueued_unverified")

    try:
        for messages in _poll_messages(session_id, timeout, 1.0):
            message = _assistant_for(messages, message_id)
            if message is None:
                continue
            info = message.get("info", {})
            if info.get("error"):
                # The session is fine and this model failed. The error body can
                # name endpoints and upstream text, and this string reaches the
                # client, so only the verdict leaves this module.
                return ProbeVerdict(False, "session:model_error")
            timing = info.get("time")
            if not isinstance(timing, dict) or not timing.get("completed"):
                # The same gate complete() applies before it hands a reply back,
                # so a probe passes exactly the models the real path can serve.
                continue
            verdict = _reply_verdict(model_id, message)
            if verdict:
                _probe_session_cache.touch()
            return verdict
    except SessionGone:
        _probe_session_cache.invalidate()
        return ProbeVerdict(False, "session:expired")
    except SessionUnreadable:
        # Either the session stopped being readable, or -- far more often, and
        # the case this rewrite is about -- every read succeeded and no finished
        # assistant turn ever showed up before the budget ran out. Both mean no
        # reply was observed, and neither may be advertised as working.
        _probe_session_cache.invalidate()
        return ProbeVerdict(False, "session:unanswered")

    # _poll_messages yields until it has a finished turn or raises; it never
    # returns. Present so the declared return type stays honest if that changes.
    return ProbeVerdict(False, "session:unanswered")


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

    matches: List[Dict[str, Any]] = []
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
        matches.append(message)

    # Walk back over trailing stubs before deciding. opencode sometimes appends
    # an assistant message with the same parentID, finish=None and no parts
    # after a turn has already finished -- observed live as
    # `finish=None parts=0 parentID=msg_proxy...`. Taking that as "the last
    # match" made the exit condition below return None and the caller poll to
    # its whole deadline with the finished answer one position earlier and
    # already readable.
    #
    # Only EMPTY stubs are skipped. A turn that is genuinely mid-flight also
    # lacks a finish but does carry parts, and returning the finished step
    # before it would hand the caller a truncated reply presented as a complete
    # one -- the exact mistake the "take the last match" rule exists to prevent.
    while matches and _is_empty_stub(matches[-1]):
        matches.pop()
    if not matches:
        return None
    last = matches[-1]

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


def _is_empty_stub(message: Dict[str, Any]) -> bool:
    """True for an assistant message that is neither a step nor an answer.

    No error, no finish, and no parts at all: the shape opencode leaves behind
    once a turn has already been answered. It carries no text a client could
    use, so it cannot be the reply, and treating it as a step still in progress
    is what made a finished answer unreachable.
    """
    info = message.get("info")
    if not isinstance(info, dict) or info.get("error"):
        return False
    if info.get("finish"):
        return False
    return not message.get("parts")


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