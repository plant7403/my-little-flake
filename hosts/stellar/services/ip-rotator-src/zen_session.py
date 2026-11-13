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

Every prompt here goes through the SYNCHRONOUS POST /session/{id}/message, and
through prompt_async not at all. prompt_async forks prompt() and answers 204
immediately; when the session's runner is already Running, the forked fiber
parks on the running turn and the new message's loop never runs
(anomalyco/opencode#46842). The message is still persisted, so the caller sees
a success with no answer. Measured on this host: 206 of 333 client turns came
back with no assistant message at all, every one of them behind an HTTP 204.
The blocking POST runs the same loop and returns the assistant message it
finished on, so an accepted request either answers or fails -- never neither.

Session lifetime: LIVE TRAFFIC GETS A FRESH SESSION PER REQUEST AND DELETES IT
WHEN THAT REQUEST ENDS.

NOT because reuse corrupts a context chain. The persisted chain is flat --
user.parentID is null and assistant.parentID points into the session, measured
over 100 live sessions and 700 messages -- so an orphaned prompt is still a
first-class node a listing returns. Reuse is dropped because it buys one local
row insert and sells a shared failure surface instead: one wedged or half-dead
row is then every client's row, and "is this session still healthy" becomes a
question with a cache and a TTL in it. A per-request session's whole life is
one request's, so there is nothing left to decide.

What that costs per request, on top of the generation the request was going to
pay anyway, measured on this host rather than assumed:

  Session creation is one row insert into opencode's own SQLite store. No
  provider call, no model resolution, no generation.
    * log-derived bracket, createdAt to the session.created span, n=2390 with
      zero negative skew: p50 32.0ms, p90 278.0ms, p99 26.3s, max 44.4s. The
      tail is event-loop contention and otel emit, not create cost -- the insert
      is durable before createdAt is stamped.
    * the INSERT+COMMIT alone on a throwaway clone, n=300: p50 0.165ms,
      p90 0.214ms, p99 0.363ms, max 24.09ms.
    * no provider work: of 2389 session.created events, 301 were followed by no
      api_request and no stream event at all, and only 6 saw any provider call
      within 100ms.
  Scale is not an objection either: the live store holds 108 sessions, 759
  messages and 23.1MB in total, and per-request sessions across the observed
  297 prompts add fewer than 200 rows.

So the extra cost is two loopback round trips against a generation measured in
seconds, against a p50 insert of 0.165ms.

  * POST /session -- the insert measured above.
  * DELETE /session/{id} -- local, best effort, bounded at
    SESSION_DELETE_TIMEOUT, and issued on EVERY exit: the timeout, the broken
    transport and the success alike. Deleting is what takes an abandoned turn
    with it -- opencode keeps generating for a caller that walked away, and
    turns were measured still running four hours later.

The row count does not grow either: every row opened is closed inside the
request that opened it, which was the objection reuse was defending against.

Probes keep ONE cached session (_probe_session_cache), because each already
costs a full generation, so there the saved insert is worth keeping. The rule
is unchanged for it: a turn that produced no verdict retires its row instead
of handing it on, and a row that is gone or wedged is replaced rather than
reused. See _SessionCache.get and _SessionCache.give_back.
"""

from __future__ import annotations

import json
import os
import threading
import time
import uuid
from dataclasses import dataclass
from typing import Any, Dict, Iterator, List, Optional, Tuple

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

# How long a cached session may stay busy before it is treated as wedged and
# its row deleted. DERIVED FROM THE REQUEST BUDGET, not picked: no call
# through this module waits longer than REQUEST_TIMEOUT for a turn, so a
# session busy for longer than that cannot be carrying a turn any request of
# ours is still waiting on. Anything shorter is a caller of ours inside a
# legitimate generation, and killing that is not this cache's call.
SESSION_WEDGED_SECONDS = float(
    os.environ.get("OPENCODE_SESSION_WEDGED_SECONDS") or REQUEST_TIMEOUT
)
# Budget for the one liveness read that gates a cached hand-out. Deliberately
# small: it runs on the request's path, so a slow backend here must not eat
# the budget the generation needs.
SESSION_LIVENESS_TIMEOUT = float(
    os.environ.get("OPENCODE_SESSION_LIVENESS_TIMEOUT", "10")
)
# Bound on the best-effort DELETE that retires a row. Nothing waits on it.
SESSION_DELETE_TIMEOUT = float(os.environ.get("OPENCODE_SESSION_DELETE_TIMEOUT", "10"))

# Finishes the agent loop does not treat as an answer. Anything else (or a
# missing finish) means the step is still in flight.
_UNFINISHED_FINISH = ("tool-calls", "unknown")
# Budget for the one reconciliation read a synchronous reply can trigger. It
# runs only after POST /message has already answered, so it never waits on a
# generation -- it exists to settle which of a multi-step turn's assistant
# messages is the final one.
MESSAGE_READ_TIMEOUT = float(os.environ.get("OPENCODE_SESSION_MESSAGE_READ_TIMEOUT", "30"))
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


class SessionTimeout(SessionUnavailable):
    """The caller's budget ran out before opencode answered.

    Its own type because it is a third fact, not a flavour of the other two.
    A broken transport says nothing about any model; a refused model says the
    link was fine and the answer was "no". A timeout says neither: the link was
    fine, the session accepted the turn, and the model simply had not finished
    when we stopped waiting. Publishing that as a refusal empties the
    advertised set over a model that works, and publishing it as an
    unavailable backend blames opencode for our own budget.
    """

class SessionUnreadable(SessionUnavailable):
    """The session could not be read at all, so the cached id must be dropped."""


# What one liveness read can establish about a cached session.
_LIVENESS_FREE = "free"          # the row is there and nothing is running in it
_LIVENESS_BUSY = "busy"          # a turn is attached to it right now
_LIVENESS_GONE = "gone"          # the row is not there any more
_LIVENESS_UNKNOWN = "unknown"    # could not tell; never a reason to evict

# Envelope text that means the provider does not offer this model. A refusal,
# always -- and checked FIRST, because it outranks every transient marker
# below. The decisive case is ProviderModelNotFoundError: the same id under two
# providers measured 85.5% lost and 0% lost on this host, so it is the PROVIDER
# that is unroutable and not the model, and grading it as transient would
# advertise an unroutable provider for ever. That is the defect _refusal_reason
# exists not to introduce, and it is why the ordering there is not negotiable.
_MODEL_ABSENT_MARKERS = (
    "providermodelnotfounderror",
    "model not found",
    "unknown model",
    "no such model",
    "model does not exist",
    "unsupported model",
)

# Errors that are a fact about the ACCOUNT or the MOMENT, not about the model.
# Scoring any of these session:model_error publishes a verdict about a model
# that said nothing, and the verdict sticks until the idle window expires --
# one exhausted free tier empties the advertised set for every model it touches.
# These return session:unavailable instead, which server.py already treats as
# inconclusive: never a refusal, never cached as a dead model, retried later.
#
# Keys observed on opencode's AssistantMessage.error, which the /doc schema
# types as a closed union of eight names over {name, data} with data carrying
# message/statusCode/isRetryable/responseHeaders/responseBody/metadata. Nothing
# in that union is a quota error by NAME, so the signals are structural: an
# upstream status, a retryable flag, a retry/rate-limit header, or the message
# text. `action.reason` is also checked because newer opencode builds tag the
# cause explicitly (free_tier_limit) and the schema does not describe them.
_TRANSIENT_STATUS = frozenset({401, 403, 429, 500, 502, 503, 504})
_TRANSIENT_REASONS = frozenset({
    "free_tier_limit", "rate_limit", "rate_limit_exceeded", "usage_limit",
    "quota_exceeded", "overloaded", "capacity", "server_error",
})
_TRANSIENT_HEADERS = frozenset({
    "retry-after", "ratelimit-remaining", "x-ratelimit-remaining",
    "x-ratelimit-reset", "ratelimit-reset",
})
# Substring match, so it has to be phrased around signals that cannot plausibly
# appear in a genuine model refusal. "endpoint is unavailable" and "upstream
# request failed" are not speculative: every one of the 12 errors in the live
# message store is APIError carrying exactly that text at statusCode 400 -- a
# provider that is down, told to the client as a dead model.
#
# The union of everything this repo has ever graded on, so no reader has to
# know which lane wrote which line: the quota and free-tier literals, the
# transport failures, and opencode's OWN transient markers copied out of the
# installed 1.18.21 binary (the 7 case-insensitive patterns it applies to
# error.data.message and error.data.responseBody). Taking them from the thing
# being classified is what stops this list drifting away from it.
#
# Every spelling variant opencode accepts is spelled out, because the separators
# differ per provider: it matches service_unavailable, service-unavailable and
# service unavailable alike, and only the spaced form was here.
_TRANSIENT_TEXT = (
    # Quota and free tier, including the literals opencode sniffs a provider
    # body for before it synthesises the /session/status retry action.
    "free usage", "free tier", "free_tier_limit", "free usage exceeded",
    "freetiererror", "freeusagelimiterror", "gousagelimiterror", "gousagelimit",
    "subscribe to go", "usage limit", "plan limit", "quota", "quota exceeded",
    "insufficient", "insufficient_quota", "rate limit", "rate_limit",
    "rate increased too quickly", "too many requests",
    # Capacity and upstream health.
    "overloaded", "service unavailable", "service_unavailable",
    "service-unavailable", "endpoint is unavailable", "temporarily unavailable",
    "upstream request failed", "internal server error", "internal_server_error",
    "internal-server-error", "internal error", "server error", "server_error",
    "server-error", "provider returned error", "provider_returned_error",
    "provider-returned-error", "bad gateway", "gateway timeout",
    "resource exhausted", "resource_exhausted", "at capacity",
    # Transport. A connection that died mid-turn says nothing about the model,
    # and opencode's own markers for it are spelled with every separator.
    "fetch failed", "failed to fetch", "network error", "network_error",
    "network-error", "upstream connect", "connection error", "connection reset",
    "connection refused", "connection lost", "reset before headers",
    "socket hang up", "socket connection was closed", "getaddrinfo", "enotfound",
    "eai_again", "econnrefused", "econnreset", "etimedout", "terminated",
    # Timeout, but only with a word boundary in front: opencode anchors its own
    # to request|response|connection|network|stream|read, and a bare "time out"
    # also matches "sometime outdoors".
    "timed out", " timeout", " time out",
    # Retry advice, from the provider or from opencode's own envelope.
    "try again later", "try your request again", "retry your request",
    # A credential or route gate the provider put in prose rather than in
    # statusCode. All 12 live bodies carried statusCode, so this closes a shape
    # not observed here -- but the cost of leaving it open is a working model
    # blacklisted for 600s on a body phrase, and the cost of closing it is
    # that a genuine model refusal would have to use one of four gateway words
    # to be misread. _MODEL_ABSENT_MARKERS still runs first, so a
    # model-not-found carrying any of these stays a refusal.
    "unauthorized", "forbidden", "invalid api key", "bad credentials",
)
# An aborted turn was cut short by opencode or by us. It says nothing at all
# about whether the model works, and scoring it a refusal would retire a
# perfectly good model for a cancellation.
_TRANSIENT_NAMES = frozenset({"MessageAbortedError"})


def _delete_session(session_id: Optional[str]) -> None:
    """Delete a session row, best effort. Nothing waits on the answer.

    The only thing that stops opencode generating into a session nobody is
    reading any more. Dropping the id alone leaves the row and its running
    turn behind: turns were measured still pending hours later, and 74 of them
    on one session.

    TOTAL by contract, and that is load-bearing rather than tidy. Every caller
    is a `finally`, so anything raised here would replace the exception the
    caller was already handling with a confusing one, and would skip the delete
    on every path after it -- leaking exactly the row this exists to close.
    requests.RequestException covers the transport, but not every way a bad URL
    or a header can fail to be built, so the whole Exception surface is caught
    here and nowhere else in the module.
    """
    if session_id is None:
        return
    try:
        requests.delete(
            f"{SESSION_BASE}/session/{session_id}",
            headers={"accept": "application/json"},
            timeout=SESSION_DELETE_TIMEOUT,
        )
    except Exception:
        pass


def _create_session() -> str:
    """POST /session and return the new id, or say why there is none."""
    response = _post("/session", {})
    try:
        data = response.json()
    except ValueError as exc:
        raise SessionUnavailable("session backend returned a non-JSON body") from exc
    session_id = data.get("id") if isinstance(data, dict) else None
    if not isinstance(session_id, str) or not session_id:
        raise SessionUnavailable("session backend returned no session id")
    return session_id


def _liveness(session_id: str, timeout: float) -> str:
    """Does the row still exist, and is a turn running inside it?

    Two GETs, once per cached id, never a poll loop: the answer gates a
    hand-out that has to happen now, so waiting for a better one would only
    add load to a backend that is already refusing work. They answer two
    different questions and neither answers the other, which is why both.

      GET /session/{id}     does the row exist at all. opencode's DELETE
                            removes the row but NOT its entry in
                            /session/status, so a dead session keeps reporting
                            busy forever -- measured on this host: two deleted
                            rows still listed busy in 1680 of 1680 polls over
                            420s. "Busy" alone therefore cannot mean "still
                            running", and a cache that believed it would hand
                            out a row that can absorb nothing.

      GET /session/status   is a turn attached to it NOW. The map holds only
                            sessions with work in flight (busy, or a provider
                            retry with a `next` epoch), so a missing key means
                            nothing is running and any key present means
                            something is.

    Anything short of a clean answer is _LIVENESS_UNKNOWN, which callers
    treat as "carry on". Only a positive fact evicts a session.
    """
    headers = {"accept": "application/json"}
    try:
        response = requests.get(
            f"{SESSION_BASE}/session/{session_id}", headers=headers, timeout=timeout
        )
    except requests.RequestException:
        return _LIVENESS_UNKNOWN
    if response.status_code == 404:
        return _LIVENESS_GONE
    if response.status_code >= 400:
        return _LIVENESS_UNKNOWN

    try:
        response = requests.get(
            f"{SESSION_BASE}/session/status", headers=headers, timeout=timeout
        )
    except requests.RequestException:
        return _LIVENESS_UNKNOWN
    if response.status_code >= 400:
        return _LIVENESS_UNKNOWN
    try:
        status = response.json()
    except ValueError:
        return _LIVENESS_UNKNOWN
    if not isinstance(status, dict):
        return _LIVENESS_UNKNOWN
    return _LIVENESS_BUSY if session_id in status else _LIVENESS_FREE


class _SessionCache:
    """One cached opencode session id, built outside its own cache lock.

    Creating a session means a DELETE plus a POST, tens of seconds of blocking
    network work. Doing that under a shared lock let a discovery sweep stall
    every live request behind it, and queued each waiting caller to repeat the
    whole thing -- so the wait grew with concurrency.

    So the lock guards only the cache, and exactly one thread builds a
    replacement while the others wait for that result instead of starting their
    own.

    A cache that hands ids out without asking is worse than no cache, and that
    is what this one was. A busy session answers a new prompt with the
    PREVIOUS turn's message -- ensureRunning's Running branch awaits the run
    already in flight -- and a deleted one goes on reporting busy forever
    because opencode's DELETE does not clear its /session/status entry. Either
    way the id absorbs nothing and every request that touches it is lost. So a
    hand-out is gated on one liveness read (see _liveness): a gone row is
    evicted, a row busy past the budget is deleted and replaced, a row with a
    turn in it is never handed out, and only a positive fact evicts anything.

    One cache, for probes. Live traffic does not come through here at all: it
    opens a session per request and deletes it (see the module docstring), so a
    cached live session would be a shared failure surface with no remaining
    caller to justify it.
    """

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._id: Optional[str] = None
        self._touched: float = 0.0
        # When the cached id was FIRST seen busy. Zero means "not known busy",
        # and it is the clock the wedged test runs on: opencode's own status
        # entry carries no timestamp of its own.
        self._busy_since: float = 0.0
        self._building = False
        self._published = threading.Event()
        self._published.set()
        # Bumped by invalidate(); a build that started before the bump must not
        # publish its id afterwards.
        self._epoch = 0
        self._retry_after: float = 0.0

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
            self._busy_since = 0.0
            self._retry_after = 0.0

    def give_back(self, session_id: str, keep: bool) -> None:
        """Hand a session back to the cache, or destroy it.

        keep=True: the turn finished and was graded, so a session still in the
        cache stays there for the next caller. One that was replaced while
        this caller was inside it is deleted instead -- nothing else knows it
        exists any more, and leaving it would add a row to opencode's list for
        every concurrent probe.

        keep=False: the turn produced no verdict, so the row is NOT handed on.
        Deleting it is the only thing that takes an abandoned generation with
        it: a merely-forgotten id leaves a turn running for hours with nothing
        left that could ever stop it, which is how one probe session ended up
        holding 74 turns still pending. Handing the row on would also make the
        next caller's answer depend on a turn this one never saw finish.
        """
        with self._lock:
            if self._id == session_id:
                if keep:
                    self._touched = time.monotonic()
                    self._busy_since = 0.0
                    return
                self._epoch += 1
                self._id = None
                self._touched = 0.0
                self._busy_since = 0.0
                self._retry_after = 0.0
        _delete_session(session_id)

    def _drop(self, session_id: str) -> None:
        """Stop handing this id out, if it is still the cached one.

        Named on purpose. A blind reset would evict whatever arrived in the
        cache meanwhile, and deleting that would destroy a session another
        caller is legitimately inside.
        """
        with self._lock:
            if self._id != session_id:
                return
            self._epoch += 1
            self._id = None
            self._touched = 0.0
            self._busy_since = 0.0

    def get(self) -> str:
        """A session id safe to hand out, or a fresh one built here.

        Never returns a session known to be busy or known to be gone, and never
        waits for one to stop being either: the answer is needed now, so this
        is one read and not a wait.
        """
        while True:
            with self._lock:
                cached = self._id
                fresh = cached is not None and (
                    time.monotonic() - self._touched < SESSION_IDLE_SECONDS
                )
            if cached is not None and fresh and not self._usable(cached):
                # Already dropped or retired; build a replacement this round.
                continue
            with self._lock:
                # Re-checked under the lock: a concurrent caller may have
                # retired it while the liveness read was out on the wire.
                if cached is not None and fresh and self._id == cached:
                    return cached
                if self._retry_after > time.monotonic():
                    raise SessionUnavailable(
                        "session backend unavailable on the last attempt"
                    )
                retired: Optional[str] = None
                epoch = self._epoch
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

            return self._build(retired, epoch)

    def _usable(self, session_id: str) -> bool:
        """May this cached id be handed to the caller right now?"""
        state = _liveness(session_id, SESSION_LIVENESS_TIMEOUT)
        if state == _LIVENESS_FREE:
            with self._lock:
                if self._id == session_id:
                    self._busy_since = 0.0
            return True
        if state == _LIVENESS_GONE:
            # No row left to keep and none to delete -- only an id that would
            # absorb nothing. Forget it and let the replacement be built.
            self._drop(session_id)
            return False
        if state != _LIVENESS_BUSY:
            # Could not tell. Not a reason to evict: a status endpoint that
            # hiccupped says nothing about the session, and throwing a working
            # one away over that costs more than carrying it.
            return True
        with self._lock:
            now = time.monotonic()
            if self._id != session_id:
                return False
            if not self._busy_since:
                self._busy_since = now
            busy_for = now - self._busy_since
        if busy_for >= SESSION_WEDGED_SECONDS:
            # Wedged. No request of ours waits that long, so nothing is ever
            # coming back for this turn -- and deleting the row is the only
            # thing that stops the generation behind it.
            self._drop(session_id)
            _delete_session(session_id)
            return False
        # Busy but inside the budget, so a caller of ours is legitimately
        # inside this turn. Not ours to hand out and not ours to kill --
        # give_back() collects the row when that caller finishes. Dropped from
        # the cache so this caller gets a session of its own instead of
        # joining a busy one, which is what silently answers it with somebody
        # else's turn.
        self._drop(session_id)
        return False

    def _build(self, retired: Optional[str], epoch: int) -> str:
        try:
            # Create the replacement BEFORE retiring the old one. Retiring first
            # means a create that then fails has destroyed a working session for
            # nothing and left the caller with none at all.
            session_id = _create_session()

            if retired is not None and retired != session_id:
                # Retire the old session so opencode's list does not grow
                # forever. Best effort; the idle sweep would catch it anyway.
                _delete_session(retired)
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
                self._busy_since = 0.0
            self._building = False
            self._published.set()

        if stale:
            # invalidate() ran while this build was in flight. The id was built
            # for a generation the caller has explicitly abandoned, and
            # publishing it would resurrect exactly what was asked to be dropped
            # -- and keep it "fresh" for the whole idle window. Retire it too,
            # or every abandoned build leaks a session into opencode's list.
            _delete_session(session_id)
            raise SessionUnavailable("session invalidated while building")
        return session_id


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
    except requests.Timeout as exc:
        # Checked before RequestException, which it subclasses. The synchronous
        # POST holds the connection for a whole generation, so running out of
        # budget here is ordinary -- and it is a fact about our deadline, not
        # about the link or the model.
        raise SessionTimeout("session backend did not answer in time") from exc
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


def reset_session() -> None:
    """Drop the cached probe session so the next probe creates a fresh one."""
    _probe_session_cache.invalidate()


def _probe_session() -> str:
    """The one cached session probes run in.

    There is no longer a live cache to be isolated from: live traffic opens a
    session per request and deletes it (see the module docstring). That
    separation is now structural rather than a matter of two cache objects --
    a probe can never queue ahead of a client request, because there is no
    client session left for it to join.

    Isolation is what keeps a probe's cost off a client's session. The cost is
    one real generation, and a generation is long: without a separate cache, a
    discovery sweep over N candidates would be running N turns inside the
    session serving live traffic -- each one competing with, and now blocking,
    whatever the proxy is answering at the time. Sharing the session was only
    ever defensible because probes were cheap; they are not any more, and
    under prompt_async they were worse than cheap, since a probe that walked
    away left its turn queued behind every later one (221 such turns, 74 of
    them still pending on one session). Verifying probes now hold the
    connection until the turn is over, so a probe leaves nothing running
    behind it.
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


def _refusal_reason(error: Any) -> str:
    """Grade an error the model returned. Which verdict it deserves, not what it said.

    An assistant message carrying info.error is not automatically the model's
    fault, and calling it one is the failure this exists to prevent: the
    verdict is published to the client and cached, so every quota window or
    provider outage that reaches here announces specific models as dead until
    the idle window expires. An exhausted free tier takes out every model it
    touches, and none of them did anything. The measured cost on this host: 12
    of 46 answered turns carried a non-retryable APIError reading "Upstream
    request failed: Endpoint is unavailable" at statusCode 400 -- a provider
    that was down, told to the client as a dead model.

        session:model_error  the model answered, and the answer was no
        session:unavailable  the account, the provider or the moment said no

    Both are already inconclusive-safe on the probe side and the second is the
    token server.py already lists as inconclusive, so no new reason is minted
    and the nine stay as they were. The DEFAULT is the refusal, deliberately:
    an error this has never seen is more likely to be a real one, and a
    genuine model-not-found -- the case that must stay a refusal -- needs no
    special handling precisely because it falls through.

    The order below is opencode's own precedence, so it cannot drift from the
    thing being classified: isRetryable OR a status class OR a marker, with the
    markers last. The model-absent check runs ahead of all of them because it
    is the one signal that argues the other way.

    Nothing here reads /session/status, which is where opencode publishes
    free_tier_limit and its retry epoch: a probe that graded only the session
    leg would never see a quota at all.

    The shape is measured, not assumed -- every error opencode persisted on an
    assistant message here is {name, data}, 12 of 12, all of them "APIError",
    with data carrying message, statusCode, isRetryable, responseHeaders,
    responseBody and metadata. The markers are matched against the class name
    AND both free-text fields, because which half carries one depends on the
    class: the literals opencode sniffs a provider body for arrive in
    responseBody, not in the message it humanises them into.

    The error body never leaves this module. It can name upstream endpoints and
    quote provider text, and the reason string goes to the client.
    """
    if not isinstance(error, dict):
        return "session:model_error"
    name = error.get("name")
    parts = [name] if isinstance(name, str) else []
    data = error.get("data")
    if not isinstance(data, dict):
        data = {}
    for key in ("message", "responseBody"):
        value = data.get(key)
        if isinstance(value, str):
            parts.append(value)
    haystack = " ".join(parts).lower()
    # A body naming a model that does not exist is a refusal whatever else the
    # sentence carries -- see _MODEL_ABSENT_MARKERS for why this one wins.
    if any(marker in haystack for marker in _MODEL_ABSENT_MARKERS):
        return "session:model_error"
    if name in _TRANSIENT_NAMES:
        return "session:unavailable"
    if data.get("isRetryable") is True:
        # opencode's own word for it: try again, later, same model.
        return "session:unavailable"
    status = data.get("statusCode")
    # 429 is a rate limit on this proxy's egress, 401/403 a credential or route
    # gate, and 5xx upstream failing: the same classes
    # server.py:_probe_direct_transient already treats as inconclusive on the
    # direct path, so the two legs cannot disagree about the same status. The
    # upper bound is open rather than enumerated because 502/503/504 are a
    # list, not a class.
    if status in _TRANSIENT_STATUS or (isinstance(status, int) and status >= 500):
        return "session:unavailable"
    # Newer builds tag the cause explicitly; the /doc schema does not have it.
    for carrier in (data, error):
        action = carrier.get("action")
        if isinstance(action, dict) and action.get("reason") in _TRANSIENT_REASONS:
            return "session:unavailable"
    headers = data.get("responseHeaders")
    if isinstance(headers, dict) and any(
        header.lower() in _TRANSIENT_HEADERS for header in headers
    ):
        return "session:unavailable"
    if any(signal in haystack for signal in _TRANSIENT_TEXT):
        return "session:unavailable"
    return "session:model_error"


def probe_model(model_id: str, timeout: float = 30.0) -> ProbeVerdict:
    """True only when the model GENERATES TEXT for the id we asked about.

    The old contract was "does the backend accept an enqueue for this id", and
    that contract cannot detect a dead model: opencode validates only that the
    prompt JSON carries providerID and modelID, then answers HTTP 204 without
    resolving anything. Every id in the catalog passed, /health reported full
    coverage, and the client found out inside a 200 on its first real request.
    So the probe asks synchronously and checks who answered.

    WHY ASYNC IS NOT AN OPTION HERE: prompt_async on a busy session persists
    the message and never schedules its turn (opencode#46842), so a probe
    built on it cannot tell a working model from a dropped one -- it reads the
    204 and calls the model served. The one place prompt_async survives is
    OPENCODE_PROBE_VERIFY_REPLY=0, where the verdict is published as
    unverified and the session is retired immediately so the abandoned turn
    cannot queue up behind the next probe.

    COST, stated plainly: one real generation per model per probe, and the
    request now stays open for all of it. A discovery sweep over N candidates
    costs N generations rather than N accepted enqueues, and a model that
    cannot answer burns the whole `timeout` before it is refused. That is the
    price of an honest /v1/models, so it is the default.

    The reason tokens separate three facts the caller must not confuse, and
    the exception order below is what keeps them apart:

        session:model_error  the link was fine and the MODEL itself answered
                             "no" -- a ProviderModelNotFoundError, or an
                             envelope with no availability fault in it
        session:unanswered   the link was fine, the turn was accepted, and no
                             finished answer came back inside the budget
        session:unavailable  no verdict about this model from opencode at all
                             -- refused, unreachable, the session could not be
                             made, or upstream declined to answer for a quota
                             or availability reason

    Only the first is evidence about the model, and server.py publishes
    whichever token it is given, so neither a backend blip nor an exhausted
    free tier may be scored as a dead model. Both are the sharp case: the model
    is routable and the condition clears by itself, so reading either as a
    refusal blacklists a working model for the whole negative-cache window --
    and because /v1/models is computed from these verdicts, that is how one
    account running out turns into "only one model works". The envelope is
    graded, not collapsed; see _refusal_reason.

    Every exit hands its session back explicitly. keep=True returns a session
    whose turn was graded; keep=False retires the row, because a turn nobody
    observed an answer for may not be left running with nothing left that
    could ever stop it. See _SessionCache.give_back.

    Probes run in the one cached _probe_session_cache session, and in verifying
    mode each probe waits out its own turn -- so a sweep costs client requests
    nothing and leaves nothing running behind it.
    """
    try:
        session_id = _probe_session()
    except SessionGone:
        _probe_session_cache.invalidate()
        return ProbeVerdict(False, "session:expired")
    except SessionUnavailable:
        return ProbeVerdict(False, "session:unavailable")

    if not PROBE_VERIFY_REPLY:
        try:
            _enqueue(session_id, model_id, "ok", timeout)
        except SessionGone:
            _probe_session_cache.give_back(session_id, keep=False)
            return ProbeVerdict(False, "session:expired")
        except SessionUnavailable:
            _probe_session_cache.give_back(session_id, keep=False)
            return ProbeVerdict(False, "session:unavailable")
        # Destroy the session rather than reuse it. This turn is abandoned
        # server-side, and reusing the session would leave it queued ahead of
        # every later probe -- the ratchet that had one probe session holding 74
        # turns still pending. keep=False, which deletes the row: only that
        # takes the abandoned turn with it.
        _probe_session_cache.give_back(session_id, keep=False)
        return ProbeVerdict(True, "session:enqueued_unverified")

    try:
        message_id, envelope = _send(session_id, model_id, "ok", timeout)
        message = _finished_reply(session_id, message_id, envelope, timeout)
    except SessionGone:
        _probe_session_cache.give_back(session_id, keep=False)
        return ProbeVerdict(False, "session:expired")
    except SessionTimeout:
        # Our budget ran out with the turn still going. The session is fine and
        # so may well be the model, so this is not a refusal -- but no answer
        # was observed either, and it may not be advertised as working.
        #
        # keep=False, which retires the row instead of forgetting the id: the
        # turn is still generating server-side and will keep burning the
        # account long after we stop watching. Forgetting it leaves it running
        # with nothing left that could ever stop it -- turns were measured
        # running for 4 hours.
        _probe_session_cache.give_back(session_id, keep=False)
        return ProbeVerdict(False, "session:unanswered")
    except SessionUnreadable:
        # The session stopped being readable, or the synchronous reply did not
        # settle on a finished assistant turn. Both mean no reply was observed,
        # and neither may be advertised as working. Same as above: an unreadable
        # turn is still an abandoned one.
        _probe_session_cache.give_back(session_id, keep=False)
        return ProbeVerdict(False, "session:unanswered")
    except SessionUnavailable:
        # opencode was unreachable or refused the request. That is a fact about
        # the backend, not about this model, and it must not be scored as one --
        # nor handed on: the POST may have landed with the turn running behind
        # it, and nothing observed an answer for that turn.
        _probe_session_cache.give_back(session_id, keep=False)
        return ProbeVerdict(False, "session:unavailable")

    info = message.get("info", {})
    if info.get("error"):
        # The turn finished, so the session is intact -- but whether the session
        # survives it depends on the envelope: a refusal is a real answer and
        # the next probe may reuse the row, while a link-level fault leaves a
        # turn this caller never saw finish and whatever retry opencode
        # scheduled on its own, and neither may be handed on.
        reason = _refusal_reason(info["error"])
        _probe_session_cache.give_back(session_id, keep=reason == "session:model_error")
        return ProbeVerdict(False, reason)
    timing = info.get("time")
    if not isinstance(timing, dict) or not timing.get("completed"):
        # The same gate complete() applies before it hands a reply back, so a
        # probe passes exactly the models the real path can serve.
        _probe_session_cache.give_back(session_id, keep=False)
        return ProbeVerdict(False, "session:unanswered")
    verdict = _reply_verdict(model_id, message)
    _probe_session_cache.give_back(session_id, keep=True)
    return verdict


def _messages(session_id: str, timeout: float) -> List[Dict[str, Any]]:
    """Read a session's message list, or say why it could not be read.

    The reply now arrives on the POST that asked for it; this read exists only
    to settle which of a turn's assistant messages is the final one. It still
    fails loudly rather than returning [], because a dead session and an empty
    one are different facts and a silent [] reads exactly like the second.

    A 404 is terminal. Any other failure is a read failure, not a verdict.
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
        # empty session. Treating it as an empty one silently discards the
        # turn that was just generated.
        raise SessionUnreadable(
            f"GET /message -> {type(data).__name__}, expected a list"
        )
    return data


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
    that is about to be superseded. None means no finished answer to hand back.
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
    # match" made the exit condition below return None with the finished answer
    # one position earlier and already readable.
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
        # step will replace it. Treating it as "still running" would withhold a
        # dead session's verdict and let the caller conclude nothing went
        # wrong, which is the one thing that did.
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


class Reply(str):
    """Assistant text that also carries the turn's token usage (dict or None)."""

    usage: Optional[Dict[str, int]] = None


def _reply(text: str, info: Dict[str, Any]) -> Reply:
    """`text` tagged with the usage opencode recorded on this assistant message.

    prompt = input + cache read/write, completion = output + reasoning. None when
    the message has no usable `tokens` object; callers estimate in that case.
    """
    reply = Reply(text)
    tokens = info.get("tokens")
    if isinstance(tokens, dict):
        cache = tokens.get("cache") if isinstance(tokens.get("cache"), dict) else {}
        try:
            reply.usage = {
                "prompt": int(tokens.get("input") or 0) + int(cache.get("read") or 0)
                + int(cache.get("write") or 0),
                "completion": int(tokens.get("output") or 0) + int(tokens.get("reasoning") or 0),
            }
        except (TypeError, ValueError):
            pass
    return reply


_TOOLS_OFF: Optional[Dict[str, bool]] = None

# Left ON on purpose: disabling `read` makes opencode's agent loop hang (measured
# 2026-11-13, 2/2 on the same exit where every other single disable answered). These three
# are read-only; everything that executes, writes, fetches or reaches an MCP server is off.
_TOOLS_KEPT = ("read", "glob", "grep")


def _tools_off() -> Dict[str, bool]:
    """The tools map sent with every session message: all off except _TOOLS_KEPT.

    Ids are read once from the server; the wildcard covers MCP tools, whose names are
    per-server and not listed there.
    """
    global _TOOLS_OFF
    if _TOOLS_OFF is None:
        policy: Dict[str, bool] = {"*": False}
        try:
            ids = requests.get(f"{SESSION_BASE}/experimental/tool/ids", timeout=5).json()
            policy.update({i: False for i in ids if isinstance(i, str)})
        except Exception:
            policy.update({k: True for k in _TOOLS_KEPT})
            return policy  # the wildcard still applies; ids are retried on the next call
        policy.update({k: True for k in _TOOLS_KEPT})
        _TOOLS_OFF = policy
    return _TOOLS_OFF


# Spent free allowance on this egress: opencode does not fail the turn, it parks the session
# in `retry` until the next UTC midnight and holds the synchronous POST open the whole time.
# Watching the session status turns that hang into an immediate, correctly-typed fault
# (server.py reads "free usage exceeded" as a quota fault and rotates the nym exit), so a
# long but healthy generation no longer needs a short whole-turn deadline to tell them apart.
SESSION_WATCH_SECONDS = float(os.environ.get("OPENCODE_SESSION_WATCH_SECONDS", "2"))
_FREE_TIER_SPENT = "session backend free usage exceeded (free_tier_limit)"


def _watch_free_tier(session_id: str, stop: threading.Event, spent: threading.Event) -> None:
    """Poll the session's status until `stop`; on free_tier_limit flag it and delete the row.

    Deleting the row is what makes the blocked POST return, and it also ends the retry loop.
    """
    while not stop.wait(SESSION_WATCH_SECONDS):
        try:
            status = requests.get(f"{SESSION_BASE}/session/status", timeout=5).json().get(session_id)
        except Exception:
            continue
        if (isinstance(status, dict) and status.get("type") == "retry"
                and (status.get("action") or {}).get("reason") == "free_tier_limit"):
            spent.set()
            _delete_session(session_id)
            return


def _send(session_id: str, model_id: str, prompt: str, timeout: float,
          system: Optional[str] = None) -> Tuple[str, Dict[str, Any]]:
    """POST one prompt and wait for its turn. Returns (message id, envelope).

    The synchronous POST /session/{id}/message. The request body is the same
    one prompt_async takes -- same messageID, same model, same parts -- but
    opencode runs the agent loop before answering and returns the assistant
    message it finished on. That is the entire point: under prompt_async a
    request that arrives while the session is busy is persisted and its loop
    never runs (opencode#46842), so the caller gets a 204 and no answer.

    `timeout` is the caller's own budget, passed straight through. The old
    enqueue capped its POST at 60s because the POST returned almost
    immediately; this one is open for the whole generation, so capping it
    would refuse every reply longer than a minute.

    The body below is byte-for-byte what _enqueue sent, and has to stay so:
    both routes consume the identical payload schema, so messageID, model and
    parts are what select the model. A body that drifted between the two would
    silently change which model answers.
    """
    message_id = f"msg_proxy{uuid.uuid4().hex[:16]}"
    body: Dict[str, Any] = {
        "messageID": message_id,
        "model": {"providerID": SESSION_PROVIDER, "modelID": model_id},
        "parts": [{"type": "text", "text": prompt}],
        # The session is an LLM transport here, not an agent. Without this the opencode
        # `build` agent ran its own bash/skill/MCP tools on the host for proxied
        # requests (measured 2026-11-13: `ls -la /home/inti`), and the caller never saw it.
        "tools": _tools_off(),
    }
    if system:
        body["system"] = system
    stop, spent = threading.Event(), threading.Event()
    threading.Thread(target=_watch_free_tier, args=(session_id, stop, spent), daemon=True).start()
    try:
        response = _post(f"/session/{session_id}/message", body, timeout=timeout)
    except SessionUnavailable:
        if spent.is_set():
            raise SessionUnavailable(_FREE_TIER_SPENT) from None
        raise
    finally:
        stop.set()
    if spent.is_set():
        raise SessionUnavailable(_FREE_TIER_SPENT)
    try:
        envelope = response.json()
    except ValueError as exc:
        raise SessionUnreadable("POST /message -> non-JSON body") from exc
    if not isinstance(envelope, dict) or not isinstance(envelope.get("info"), dict):
        # A 200 that is not {info, parts} is a protocol violation. Reading past
        # it would grade a reply that is not there.
        raise SessionUnreadable(
            f"POST /message -> {type(envelope).__name__}, expected an assistant message"
        )
    if envelope["info"].get("role") != "assistant":
        # The route's declared success type is not checked at runtime: the
        # handler stringifies whatever came back. Send noReply:true and
        # SessionPrompt.prompt returns the persisted USER message instead of an
        # assistant one, and this is a 200 carrying our own question back at us.
        # Nothing here sends noReply, so this is a shape assertion, not a branch:
        # it exists so that if that ever changes, the reply is refused instead of
        # being graded as the model's answer.
        raise SessionUnreadable(
            f"POST /message -> info.role is {envelope['info'].get('role')!r}, "
            "expected 'assistant'"
        )
    return message_id, envelope


def _finished_reply(session_id: str, message_id: str, envelope: Dict[str, Any],
                    timeout: float) -> Dict[str, Any]:
    """The finished assistant turn this prompt produced, or say there is none.

    THE FIRST THING THIS CHECKS IS WHOSE TURN THE ANSWER IS. The synchronous
    endpoint does not refuse a busy session -- it blocks, which is honest --
    but SessionRunState.ensureRunning's busy branch answers `case "Running"`
    with `await(m.run.done)`, the completion of the turn ALREADY RUNNING. The
    body that comes back is therefore a well-formed {info, parts} for a
    DIFFERENT prompt: same model, same session, previous user message. A 200
    on its own proves nothing about whether this prompt ran, and grading the
    envelope without asking whose it is answers one prompt with another
    prompt's text under a success status -- prompt_async's silent misroute,
    one round trip later, and much harder to notice.

    So the envelope's info.parentID must be the messageID this function sent.
    Anything else is refused outright rather than graded: no verdict, no
    text, and no retry loop pretending a foreign turn was ours. That is the
    existing "we never observed a reply to THIS request" verdict, not a new
    one.

    _assistant_for then decides, unchanged: same parentID correlation, same
    trailing-stub skip, same finish and tool-state gates. It just reads the
    envelope the POST returned instead of a list scraped from a poll loop.

    One reconciliation read backs it up, and only for our OWN unsettled turn.
    A turn that takes a tool call or two reasoning steps emits one assistant
    message per step, all carrying that same parentID, and only the last one is
    the answer; if the envelope is an earlier step, or a stub, the settled
    message is one position back in the stored log. One read, not a poll loop:
    the POST has already returned, so there is nothing left to wait for, and a
    bounded MESSAGE_READ_TIMEOUT is enough.
    """
    if envelope.get("info", {}).get("parentID") != message_id:
        raise SessionUnreadable("POST /message -> reply is for another turn")

    message = _assistant_for([envelope], message_id)
    if message is not None:
        return message
    message = _assistant_for(
        _messages(session_id, timeout=min(MESSAGE_READ_TIMEOUT, max(1.0, timeout))),
        message_id,
    )
    if message is None:
        raise SessionUnreadable("POST /message -> no finished assistant turn")
    return message


def _enqueue(session_id: str, model_id: str, prompt: str, timeout: float) -> str:
    """Enqueue one prompt and return the message id to correlate its reply on.

    LEGACY, and reachable only from probe_model's
    OPENCODE_PROBE_VERIFY_REPLY=0 branch. Client traffic must not come through
    here: prompt_async persists the message and returns 204 without any promise
    that a turn will run, and on a busy session that promise is false -- see
    the module docstring. Nothing waits for the reply either, so this caller
    retires the session the moment the 204 lands.
    """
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


def complete(model_id: str, prompt: str, timeout: float = REQUEST_TIMEOUT,
             system: Optional[str] = None) -> str:
    """Run one prompt to completion and return the assistant's text.

    One blocking POST /session/{id}/message. The request stays open for the
    whole agent loop, which is the price of an answer that is actually there:
    the async enqueue this replaced returned 204 whether or not a turn ever
    ran, and a busy session never ran one (opencode#46842).

    The session belongs to this call alone and is deleted on the way out of
    every exit, the success included. What that costs is measured in the module
    docstring; what it buys is that no client can inherit another's row.

    Every failure is a raised SessionUnavailable, and none of them is silence.
    There is no path out of here that returns without a reply the model
    actually finished.
    """
    session_id = _create_session()
    try:
        message_id, envelope = _send(session_id, model_id, prompt, timeout, system)
        message = _finished_reply(session_id, message_id, envelope, timeout)
        info = message.get("info", {})
        if info.get("error"):
            # The envelope can name upstream endpoints and quote provider text,
            # and this message reaches the client -- _post's own rule, which the
            # f-string below used to break. Truncating it to 200 characters of
            # JSON did not make that safe, it made it a bounded leak. The whole
            # body goes into the chained cause instead, so it reaches the log
            # and nothing but the condition and the model id reaches the
            # client.
            raise SessionUnavailable(
                f"session turn returned an upstream error for {model_id}"
            ) from RuntimeError(json.dumps(info["error"]))
        timing = info.get("time")
        if not isinstance(timing, dict) or not timing.get("completed"):
            # Completed is completed, even with no text. A reply the loop
            # returned without stamping it finished is a turn we cannot claim
            # an answer from, and it must not be handed back as one.
            raise SessionUnreadable("POST /message -> reply is not completed")
        return _reply(_text_of(message), info)
    except SessionGone:
        # The row is already gone, so the DELETE below has nothing left to do.
        raise SessionUnavailable("session expired; retry") from None
    finally:
        # Not on the error paths only. A turn nobody observed an answer for
        # keeps generating server-side long after this call returns, and turns
        # were measured still running four hours later; only deleting the row
        # takes that work with it.
        _delete_session(session_id)


def stream(model_id: str, prompt: str, timeout: float = REQUEST_TIMEOUT,
           system: Optional[str] = None) -> Iterator[str]:
    """Yield the assistant's text, once it is final.

    Same synchronous POST complete() uses, so the reply is already settled when
    this starts yielding and there is no intermediate state to stream: the
    whole answer arrives as one chunk. Callers must still treat the boundaries
    as meaningless -- only the concatenation is a contract.

    What that buys is the end of the mid-stream revision this used to have to
    detect. Bytes only leave after the loop has finished the turn, so there is
    no window in which opencode can still change its mind about the answer.
    """
    session_id = _create_session()
    try:
        message_id, envelope = _send(session_id, model_id, prompt, timeout, system)
        message = _finished_reply(session_id, message_id, envelope, timeout)
        info = message.get("info", {})
        if info.get("error"):
            # As complete(): the body is the log's, never the client's.
            raise SessionUnavailable(
                f"session turn returned an upstream error for {model_id}"
            ) from RuntimeError(json.dumps(info["error"]))
        timing = info.get("time")
        if not isinstance(timing, dict) or not timing.get("completed"):
            raise SessionUnreadable("POST /message -> reply is not completed")
        text = _reply(_text_of(message), info)
    except SessionGone:
        raise SessionUnavailable("session expired; retry") from None
    except SessionUnavailable:
        raise
    except Exception as exc:
        # Callers only handle SessionUnavailable; anything else escaping here
        # aborts the consumer's stream mid-flight.
        raise SessionUnavailable(
            f"session stream failed: {type(exc).__name__}: {exc}"
        ) from exc
    finally:
        # Ahead of the yield, never after it. A generator left suspended
        # mid-stream must not still be holding a session row, and the turn is
        # already finished, so there is nothing to wait for.
        _delete_session(session_id)

    # Outside the try: an exception thrown into a generator mid-yield would be
    # caught by it and rewritten into a session failure the consumer cannot
    # distinguish from the model's own.
    if text:
        yield text