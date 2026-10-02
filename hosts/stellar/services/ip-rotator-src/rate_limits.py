"""Upstream limit semantics for the ip-rotator proxy.

Two rules this module exists to keep:

1. A 429 is an upstream *limit* verdict and it carries a retry hint. Classify
   it faithfully -- an exhausted quota is not the same event as a transient
   rate limit -- and never drop the backoff the upstream bothered to send.
2. A 401 is an *authentication* verdict. It is not a rate limit, it must never
   be reported as one, and it must never be handed a Retry-After: an invalid
   credential does not start working because the client waited.

Everything here is pure: the classifier holds no state between calls, so it
needs no lock, cannot grow a per-key dictionary, and has nothing to reset.
Bodies are read under a hard byte bound.
"""

import json
import math
import time
from email.utils import parsedate_to_datetime
from datetime import timezone

# A refusal envelope is small. Reading without a bound would let one upstream
# response decide how much memory this process uses.
_BODY_LIMIT = 8192

# A Retry-After past a year is not a backoff hint, it is an upstream bug.
# Forwarding it would tell the client to retry in centuries, which is worse
# than saying nothing at all.
_MAX_RETRY_AFTER = 365 * 24 * 3600

# Upstream reports these when a plan's allowance is spent down, as opposed to
# being throttled right now. They need different client behaviour, so they must
# not collapse into one category.
QUOTA_ERROR_TYPES = frozenset(
    {"FreeUsageLimitError", "GoUsageLimitError", "BlackUsageLimitError"}
)


def _drain_stream(response, limit: int = _BODY_LIMIT) -> bytes:
    """Read a bounded prefix off the stream iterator.

    curl_cffi never writes the non-stream buffer for a streamed response, so
    ``.content`` is empty and ``.json()`` raises on empty bytes while the real
    body sits on the iterator. Without this the classifier silently degrades to
    a generic category for every ``stream: true`` client, which is most of them.
    """
    collected = bytearray()
    try:
        for piece in response.iter_content(chunk_size=1024):
            collected.extend(piece or b"")
            if len(collected) >= limit:
                break
    except Exception:
        # Not a streaming response, or the stream is already spent. Either way
        # there is nothing further to read here.
        return bytes(collected)
    return bytes(collected)


def _decode_body(response, limit: int = _BODY_LIMIT):
    """Return the upstream body as a Python object, never raising."""
    raw = getattr(response, "content", b"") or b""
    if isinstance(raw, str):
        raw = raw.encode("utf-8", "replace")
    if not raw:
        raw = _drain_stream(response, limit)
    if not raw:
        # Some transports expose only the parsed accessor.
        try:
            return response.json()
        except Exception:
            return {"error": {"type": "upstream_rate_limit", "message": ""}}
    try:
        return json.loads(raw.decode("utf-8", "replace"))
    except Exception:
        # Keep the upstream's own words: a plain-text refusal ("quota exceeded")
        # is the only evidence of what happened.
        return {
            "error": {
                "type": "upstream_rate_limit",
                "message": raw[:2000].decode("utf-8", "replace"),
            }
        }


def _error_type(payload) -> str:
    """Extract ``error.type`` without assuming the envelope is an object.

    Upstream returns ``{"error": null}`` and ``{"error": "Unauthorized"}`` as
    readily as ``{"error": {...}}``. Calling ``.get`` on those turned a 429 into
    an unhandled exception, and the caller had already counted the request as
    rate-limited, so the client got a 500 for a limit it should have been told
    about.
    """
    if not isinstance(payload, dict):
        return ""
    envelope = payload.get("error")
    if isinstance(envelope, dict):
        return str(envelope.get("type") or "")
    return ""


def _parse_retry_after(value, now: float | None = None) -> int | None:
    """Parse a Retry-After header into whole seconds, never raising.

    RFC 9110 section 10.2.3 allows two forms: delta-seconds and an HTTP-date.
    The delta form was handled; the date form raised ValueError, was swallowed,
    and reached the client with no backoff at all.
    """
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None

    try:
        seconds = float(text)
    except (TypeError, ValueError):
        pass
    else:
        # inf/NaN reach here for headers like "1e400"; int() on them raises
        # OverflowError, which the old narrow except did not catch.
        if not math.isfinite(seconds):
            return None
        if seconds > _MAX_RETRY_AFTER:
            return None
        # Round up: truncating "0.9" to 0 tells a client to retry immediately
        # against an upstream that just asked it to wait.
        return max(0, math.ceil(seconds))

    # HTTP-date is an absolute instant, so this is the one place in the proxy
    # that legitimately needs the wall clock: a monotonic reading would place
    # the deadline in the wrong century.
    try:
        when = parsedate_to_datetime(text)
    except (TypeError, ValueError):
        return None
    if when is None:
        return None
    if when.tzinfo is None:
        when = when.replace(tzinfo=timezone.utc)
    reference = time.time() if now is None else now
    delta = when.timestamp() - reference
    if delta <= 0 or delta > _MAX_RETRY_AFTER:
        return 0 if delta <= 0 else None
    return math.ceil(delta)


def _auth_category(status: int, payload) -> str:
    """Category for an upstream refusal that is not a rate limit.

    No caller passes these today -- every caller guards on 429 first. This
    exists so that if one ever does, an expired credential is reported as an
    auth failure rather than as a quota the client should wait out.
    """
    if status in (401, 403):
        return "auth"
    return "upstream_error"


def classify_upstream_429(response) -> tuple[str, int | None, object]:
    """Classify an upstream refusal; preserve limit semantics and the backoff.

    A 429 is not evidence of an IP block, and a 401 is not a limit at all.
    """
    status = getattr(response, "status_code", None)

    try:
        headers = response.headers
    except Exception:
        headers = {}
    retry_seconds = _parse_retry_after(headers.get("retry-after"))

    payload = _decode_body(response)

    if status is not None and status != 429:
        # No retry hint: waiting does not fix an auth failure, and forwarding
        # one would have the client sit idle instead of surfacing a bad key.
        return _auth_category(status, payload), None, payload

    error_type = _error_type(payload)
    if error_type in QUOTA_ERROR_TYPES:
        category = "quota"
    elif error_type == "RateLimitError":
        category = "rate_limit"
    else:
        category = "upstream_rate_limit"
    return category, retry_seconds, payload