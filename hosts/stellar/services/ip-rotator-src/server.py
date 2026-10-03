import ast
import builtins
import asyncio
import json
import logging
import os
import random
import signal
import sqlite3
import threading
import time
import uuid
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Any, AsyncGenerator, Dict, List, Optional
from urllib.error import HTTPError, URLError
from urllib.request import Request as UrlRequest, urlopen

import uvicorn
from fastapi import FastAPI, Request, HTTPException
from fastapi.responses import StreamingResponse, JSONResponse, HTMLResponse, Response
from fastapi.templating import Jinja2Templates
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
from prometheus_client import Counter, Gauge, Histogram, generate_latest, CONTENT_TYPE_LATEST

from curl_cffi import requests as cffi_requests
from rate_limits import classify_upstream_429
import zen_session
from rotator import flow_lock, active_flows_count, get_public_ip, get_ip_location

# -----------------------------------------------------------------------------
# Constants
# -----------------------------------------------------------------------------
IP_HISTORY_LIMIT = 20
PAGE_SIZE = 5
BACKOFF_CAP = 30
POLL_ATTEMPTS = 6
WARP_ROTATION_ATTEMPTS = 4
WARP_POST_ROTATION_SLEEP = 3
DEFAULT_PROMPT_TOKENS = 50
DEFAULT_COMPLETION_TOKENS = 100
STREAM_CHUNK_SIZE = 4096
MODEL_DISCOVERY_INTERVAL = 300
MODEL_PROBES = int(os.environ.get("MODEL_PROBES", "12"))
MODEL_PROBE_BUDGET_SECONDS = float(os.environ.get("MODEL_PROBE_BUDGET_SECONDS", "600"))
MODEL_PROBE_TIMEOUT = int(os.environ.get("MODEL_PROBE_TIMEOUT", "20"))
MODEL_PROBE_VERIFY_TIMEOUT = int(os.environ.get("MODEL_PROBE_VERIFY_TIMEOUT", "90"))
DASHBOARD_REFRESH_INTERVAL = 3
STARTUP_TIME = time.time()


# ---------------------------------------------------------------------------
# Import-time unbound-name audit.
#
# This module shipped two bugs of exactly this shape and both were invisible
# until they hurt: a deleted `_session_lock` left three live references (every
# session probe died with NameError while /health said "healthy"), and the
# /v1/messages and /v1/responses refusal branches referenced `payload`, a local
# of a *different* handler, and raised NameError on the refusal path. Neither
# shows up in a test that only exercises the success path, and neither shows up
# in the logs until a request reaches the broken line.
#
# So the module refuses to import while any name is loaded but never bound.
# Fatal on purpose: a guard that only warns is a guard nobody reads. The audit
# is verified against the finished file (zero findings) and against both of the
# shipped bugs reconstructed from it, and it is the reason a future edit that
# renames a binding cannot reach a running service.
# ---------------------------------------------------------------------------
BUILTINS = set(dir(builtins))

# Names that are always fine.
_IGNORE = BUILTINS | {"__file__", "__name__", "__doc__", "__package__", "__spec__",
                      "__loader__", "__builtins__", "__debug__", "__path__", "__all__"}


class _Scope:
    __slots__ = ("bound", "loads", "star", "decls")

    def __init__(self):
        self.bound = set()
        self.loads = []       # (name, lineno)
        self.star = False     # saw `import *`
        self.decls = set()    # names declared global/nonlocal


def _bind_target(node, scope):
    if isinstance(node, ast.Name):
        scope.bound.add(node.id)
    elif isinstance(node, (ast.Tuple, ast.List)):
        for e in node.elts:
            _bind_target(e, scope)
    elif isinstance(node, ast.Starred):
        _bind_target(node.value, scope)


def _collect(node, scope, outer_ok):
    """Record loads, and bind everything bound in THIS scope.

    Nested defs must not contribute their own bindings to the enclosing scope:
    doing so makes every function parameter in the file look module-global and
    silently hides exactly the bug this is for (a handler naming a local that
    belongs to a sibling handler). Only the def's own NAME is the enclosing
    scope's binding.
    """
    stack = list(node) if isinstance(node, list) else [node]
    while stack:
        n = stack.pop()
        if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            # The def's NAME belongs to this scope; its body does not.
            scope.bound.add(n.name)
            continue  # the caller chains scopes into nested defs properly
        stack.extend(ast.iter_child_nodes(n))
        child = n
        # `global x` / `nonlocal x` move x out of local binding entirely.
        if isinstance(child, (ast.Global, ast.Nonlocal)):
            scope.decls.update(child.names)
            scope.bound.update(child.names)
        elif isinstance(child, ast.Import):
            for a in child.names:
                scope.bound.add((a.asname or a.name).split(".")[0])
        elif isinstance(child, ast.ImportFrom):
            for a in child.names:
                if a.name == "*":
                    scope.star = True
                else:
                    scope.bound.add(a.asname or a.name)
        elif isinstance(child, ast.ExceptHandler) and child.name:
            scope.bound.add(child.name)
        elif isinstance(child, ast.Name):
            if isinstance(child.ctx, (ast.Store, ast.Del)):
                scope.bound.add(child.id)
            elif isinstance(child.ctx, ast.Load):
                scope.loads.append((child.id, child.lineno))
        elif isinstance(child, ast.arg):
            scope.bound.add(child.arg)
        elif isinstance(child, ast.alias):
            pass


def _scope_of(fn):
    """Bindings and loads owned by fn's own body, nested bodies excluded."""
    scope = _Scope()
    a = fn.args
    for arg in [*a.posonlyargs, *a.args, *a.kwonlyargs, a.vararg, a.kwarg]:
        if arg is not None:
            scope.bound.add(arg.arg)
    for stmt in fn.body:
        _collect(stmt, scope, None)
    return scope


def _walk_fn(fn, ok, problems, cls_depth=0):
    """Audit fn, then recurse into nested defs with fn's bindings visible."""
    scope = _scope_of(fn)
    visible = ok | scope.bound | scope.decls
    if not scope.star:
        for name, lineno in scope.loads:
            if name not in visible:
                problems.append((fn.name, lineno, name))
    for node in _own_nested(fn):
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            _walk_fn(node, visible, problems, cls_depth)
        elif isinstance(node, ast.ClassDef):
            # A class body does NOT create a closure scope: names it binds are
            # invisible to methods defined inside it. Audit its methods with
            # the same `visible` set rather than with the class body's.
            for sub in node.body:
                if isinstance(sub, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    _walk_fn(sub, visible, problems, cls_depth + 1)


def _own_nested(fn):
    """Direct child FunctionDef/AsyncFunctionDef/ClassDef of fn's own body."""
    out = []
    def scan(body):
        for stmt in body:
            for field in ("body", "orelse", "finalbody"):
                inner = getattr(stmt, field, None)
                if isinstance(inner, list):
                    for n in inner:
                        if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                            out.append(n)
                if field == "body":
                    handlers = getattr(stmt, "handlers", None) or []
                    for h in handlers:
                        for n in h.body:
                            if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                                out.append(n)
    scan(fn.body)
    return out


def _audit_unbound_names(tree):
    problems = []
    module = _Scope()
    for stmt in tree.body:
        _collect(stmt, module, None)
    if module.star:
        return problems
    base = module.bound | _IGNORE
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            _walk_fn(node, base, problems, 0)
        elif isinstance(node, ast.ClassDef):
            for sub in node.body:
                if isinstance(sub, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    _walk_fn(sub, base, problems, 1)
    return problems

def _assert_no_unbound_names(path: Optional[str] = None) -> None:
    findings = _audit_unbound_names(ast.parse(open(path or __file__).read()))
    if findings:
        where = path or __file__
        detail = ", ".join(f"line {line}: {name!r} in {fn}()" for fn, line, name in findings[:8])
        raise RuntimeError(
            f"{where}: refusing to start, {len(findings)} name(s) are used but never "
            f"bound in the scope that uses them: {detail}"
        )


_assert_no_unbound_names()
ENABLE_HTTP2 = os.environ.get("ENABLE_HTTP2", "false").lower() in ("true", "1", "yes")
STREAM_TIMEOUT = 600
FLOW_LEASE_TTL_SECONDS = int(os.environ.get("FLOW_LEASE_TTL_SECONDS", "90"))
FLOW_LEASE_HEARTBEAT_SECONDS = int(os.environ.get("FLOW_LEASE_HEARTBEAT_SECONDS", "15"))

# -----------------------------------------------------------------------------
# Health contract
# -----------------------------------------------------------------------------
# /health used to answer "healthy" whenever the metrics database could run a
# SELECT 1. That is why it read healthy for hours while 14 of 15 models were
# dead, every model probe had failed, and not one egress rotation had ever
# succeeded. The database says nothing about whether the proxy can serve.
#
# The rules below are decisions, and each one is load-bearing:
#
#   confirmed == 0      -> "unhealthy". The proxy can serve nothing at all, so
#     every request a client makes is guaranteed to fail. There is no partial
#     credit: calling that "degraded" would be soft-pedalling a proxy that
#     advertises an empty /v1/models.
#   refused   > 0       -> "degraded". At least one id the upstream catalog
#     offers is not servable. This is deliberately zero-tolerance. A tolerance
#     has to be a number, and every number lies on exactly the day it matters:
#     one dead model out of fifteen is the shape this service actually broke
#     in, so any tolerance loose enough to look reasonable would have called
#     that healthy and the tolerance is the bug.
#   otherwise           -> "healthy", and only then.
#
# An id that was never probed is NOT a failure. MODEL_PROBES and
# MODEL_PROBE_BUDGET_SECONDS can legitimately stop a cycle short, and reporting
# an unmeasured id as a dead model would be the same lie in the other
# direction. Those are counted separately so the number is visible rather than
# folded into the verdict.
#
# MODEL_COVERAGE_ALERT_MIN_LOST is the same threshold applied to the alert, not
# to /health: the alert is deduplicated and rate-limited (see _RateLimitedAlert)
# so that it stays cheap enough to always be on.
MODEL_COVERAGE_ALERT_MIN_LOST = int(os.environ.get("MODEL_COVERAGE_ALERT_MIN_LOST", "1"))
MODEL_COVERAGE_ALERT_INTERVAL_SECONDS = float(os.environ.get("MODEL_COVERAGE_ALERT_INTERVAL_SECONDS", "900"))
# Cap on ids listed in /health and in an alert line. The counts are exact; only
# the enumeration is bounded, so a large catalog cannot turn a status endpoint
# into a payload nobody reads.
MODEL_HEALTH_MAX_IDS = int(os.environ.get("MODEL_HEALTH_MAX_IDS", "25"))
# How long the direct path stays marked unauthorized without new evidence. A
# latch would be wrong because the real symptom is intermittent -- some upstream
# nodes accept the anonymous bearer token and some reject it -- and a TTL both
# lets the path recover by itself and stops a single unlucky request from
# blacklisting it for ever.
DIRECT_AUTH_TTL_SECONDS = float(os.environ.get("DIRECT_AUTH_TTL_SECONDS", "300"))
DIRECT_AUTH_ALERT_INTERVAL_SECONDS = float(os.environ.get("DIRECT_AUTH_ALERT_INTERVAL_SECONDS", "300"))

# What the client is told when the session fallback fails. Previously the raw
# exception was serialised into the SSE body, which carried the internal
# session id and upstream port to whoever called the proxy -- for exactly the
# models the direct path refuses, which is nearly all of them. The full
# exception still reaches the log.
SESSION_CLIENT_ERROR = "The upstream session backend is unavailable for this model. Please retry."

# -----------------------------------------------------------------------------
# JSON Structured Logging
# -----------------------------------------------------------------------------
class JSONFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        log_entry = {
            "timestamp": self.formatTime(record, self.datefmt or "%Y-%m-%dT%H:%M:%S"),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        if record.exc_info and record.exc_info[0]:
            log_entry["exception"] = self.formatException(record.exc_info)
        return json.dumps(log_entry)

# -----------------------------------------------------------------------------
# Proxy Pool / Custom Proxy List Support
# -----------------------------------------------------------------------------
PROXY_FILE = Path(os.environ.get("PROXY_LIST_FILE", "/app/data/proxies.txt"))
_proxy_pool: List[str] = []
_proxy_index = 0
_proxy_lock = threading.Lock()

def load_proxy_list():
    global _proxy_pool
    proxies = []
    if PROXY_FILE.exists():
        try:
            with open(PROXY_FILE, "r", encoding="utf-8") as f:
                lines = [line.strip() for line in f if line.strip() and not line.startswith("#")]
                proxies.extend(lines)
        except Exception as e:
            log.error(f"Error reading proxies.txt: {e}")
    env_proxies = os.environ.get("PROXY_LIST", "").strip()
    if env_proxies:
        proxies.extend([p.strip() for p in env_proxies.split(",") if p.strip()])
    _proxy_pool = list(dict.fromkeys(proxies))
    if _proxy_pool:
        log.info(f"Loaded {len(_proxy_pool)} custom proxies into pool.")

def get_next_outbound_proxy() -> Optional[Dict[str, str]]:
    global _proxy_index
    with _proxy_lock:
        if _proxy_pool:
            proxy_url = _proxy_pool[_proxy_index % len(_proxy_pool)]
            _proxy_index += 1
            return {"http": proxy_url, "https": proxy_url}
        custom_proxy = os.environ.get("CUSTOM_OUTBOUND_PROXY", "").strip()
        if custom_proxy:
            return {"http": custom_proxy, "https": custom_proxy}

# -----------------------------------------------------------------------------
# SQLite — WAL mode + retry for concurrent safety
# -----------------------------------------------------------------------------
DB_FILE = Path(os.environ.get("METRICS_DB_PATH", "/app/data/metrics.db"))
_db_lock = threading.Lock()

def _get_conn():
    conn = sqlite3.connect(str(DB_FILE), timeout=5)
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA synchronous=NORMAL")
    return conn

def _db_execute(statement: str, params=()):
    for attempt in range(3):
        try:
            with _db_lock:
                conn = _get_conn()
                try:
                    cursor = conn.cursor()
                    cursor.execute(statement, params)
                    conn.commit()
                    return cursor
                finally:
                    conn.close()
        except sqlite3.OperationalError as e:
            if "busy" in str(e).lower() and attempt < 2:
                time.sleep(0.1 * (attempt + 1))
                continue
            raise

def _db_fetchall(statement: str, params=()) -> list:
    for attempt in range(3):
        try:
            with _db_lock:
                conn = _get_conn()
                try:
                    cursor = conn.cursor()
                    cursor.execute(statement, params)
                    return cursor.fetchall()
                finally:
                    conn.close()
        except sqlite3.OperationalError as e:
            if "busy" in str(e).lower() and attempt < 2:
                time.sleep(0.1 * (attempt + 1))
                continue
            raise

def init_db():
    DB_FILE.parent.mkdir(parents=True, exist_ok=True)
    _db_execute("""
        CREATE TABLE IF NOT EXISTS model_usage (
            model_name TEXT PRIMARY KEY,
            requests INTEGER DEFAULT 0,
            prompt_tokens INTEGER DEFAULT 0,
            completion_tokens INTEGER DEFAULT 0,
            total_tokens INTEGER DEFAULT 0,
            estimated_cost_usd REAL DEFAULT 0.0,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    """)
    _db_execute("""
        CREATE TABLE IF NOT EXISTS ip_history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ip TEXT,
            country TEXT,
            flag TEXT,
            timestamp TEXT,
            reason TEXT,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    """)
    _db_execute("""
        CREATE TABLE IF NOT EXISTS warp_quality (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT,
            success INTEGER,
            latency_ms REAL,
            old_ip TEXT,
            new_ip TEXT
        )
    """)
    _db_execute("""
        CREATE TABLE IF NOT EXISTS active_flow_leases (
            lease_id TEXT PRIMARY KEY,
            expires_at REAL NOT NULL
        )
    """)


def acquire_flow_lease() -> str:
    lease_id = uuid.uuid4().hex
    touch_flow_lease(lease_id)
    return lease_id


def touch_flow_lease(lease_id: str) -> None:
    _db_execute(
        "INSERT OR REPLACE INTO active_flow_leases (lease_id, expires_at) VALUES (?, ?)",
        (lease_id, time.time() + FLOW_LEASE_TTL_SECONDS),
    )


def release_flow_lease(lease_id: str) -> None:
    _db_execute("DELETE FROM active_flow_leases WHERE lease_id = ?", (lease_id,))


def release_lease_in_background(lease_id: str) -> None:
    """Release a flow lease without blocking, and without needing an await.

    release_flow_lease() performs a synchronous sqlite write that can retry for
    ~300ms under contention, which must not happen on the event loop. It is
    dispatched as its own task so the caller needs no `await` -- required by
    the streaming finaliser, where an await would be cancelled by a client
    disconnect. If the task never runs (loop shutting down), the lease row
    still expires via FLOW_LEASE_TTL_SECONDS and the rotator's sweep removes it.
    """
    try:
        asyncio.get_running_loop().create_task(asyncio.to_thread(release_flow_lease, lease_id))
    except RuntimeError:
        # No running loop: the row expires on its own, so dropping it is safe.
        pass

def log_ip_rotation_to_db(ip: str, country: str, flag: str, timestamp: str, reason: str):
    try:
        _db_execute(
            "INSERT INTO ip_history (ip, country, flag, timestamp, reason) VALUES (?, ?, ?, ?, ?)",
            (ip, country, flag, timestamp, reason)
        )
    except Exception as e:
        log.error(f"Failed to log IP rotation to DB: {e}")

def load_ip_history_from_db() -> List[Dict[str, any]]:
    if not DB_FILE.exists():
        return []
    try:
        rows = _db_fetchall(
            "SELECT ip, country, flag, timestamp, reason FROM ip_history ORDER BY id DESC LIMIT ?",
            (IP_HISTORY_LIMIT,)
        )
        history = []
        for r in reversed(rows):
            history.append({
                "ip": r[0], "country": r[1], "flag": r[2],
                "timestamp": r[3], "reason": r[4]
            })
        return history
    except Exception as e:
        log.error(f"Error loading IP history from DB: {e}")
        return []

def load_metrics_from_db() -> Dict[str, Dict[str, any]]:
    if not DB_FILE.exists():
        return {}
    try:
        rows = _db_fetchall(
            "SELECT model_name, requests, prompt_tokens, completion_tokens, total_tokens, estimated_cost_usd FROM model_usage"
        )
        stats = {}
        for r in rows:
            stats[r[0]] = {
                "requests": r[1], "prompt_tokens": r[2],
                "completion_tokens": r[3], "total_tokens": r[4],
                "estimated_cost_usd": r[5]
            }
        return stats
    except Exception as e:
        log.error(f"Error loading metrics from DB: {e}")
        return {}

# -----------------------------------------------------------------------------
# Prometheus Metrics
# -----------------------------------------------------------------------------
prom_requests_total = Counter("proxy_requests_total", "Total proxied requests", ["model", "endpoint"])
prom_requests_success = Counter("proxy_requests_success", "Successful proxied requests", ["model"])
prom_requests_rate_limited = Counter("proxy_requests_rate_limited", "Rate-limited requests", ["model"])
prom_rotation_count = Counter("proxy_rotations_total", "Total WARP rotations")
prom_active_flows = Gauge("proxy_active_flows", "Currently active streaming flows")
prom_request_duration = Histogram("proxy_request_duration_seconds", "Request duration", ["model", "endpoint"],
                                   buckets=(0.1, 0.5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0, 120.0))
prom_warp_health = Gauge("proxy_warp_health", "WARP health (1=healthy, 0=unhealthy)")
# Requests the direct Zen path refused and the local opencode session served.
# This is the counter that was silently zero while the proxy looked healthy
# while offering only one of fourteen models.
prom_fallback_session_total = Counter("proxy_fallback_session_total", "Requests served via the opencode session upstream", ["model"])
# Model coverage. /health answering "healthy" was worthless while these said
# nothing, so the same numbers are exported: a scrape or an alert rule can now
# see the collapse that the HTTP body used to hide.
prom_models_confirmed = Gauge("proxy_models_confirmed", "Models currently advertised by /v1/models")
prom_model_coverage = Gauge("proxy_model_coverage", "Confirmed models divided by candidates probed, last completed cycle")
prom_probe_failures_total = Counter("proxy_probe_failures_total", "Model probes that did not get HTTP 200, by reason", ["reason"])
# A 401 is not a rate limit, so it gets its own counter rather than sharing one.
prom_upstream_unauthorized_total = Counter("proxy_upstream_unauthorized_total", "Upstream 401s of the credential this proxy presents", ["endpoint"])
prom_upstream_client_unauthorized_total = Counter("proxy_upstream_client_unauthorized_total", "Upstream 401s of a client-supplied credential, passed through", ["endpoint"])
prom_coverage_alert_total = Counter("proxy_coverage_alert_total", "Coverage-drop alerts emitted", ["status"])


# -----------------------------------------------------------------------------
# Alert deduplication
# -----------------------------------------------------------------------------
class _RateLimitedAlert:
    """Speak once for a fault, then at most once per interval while it persists.

    The failures this change exists to fix were invisible for hours because the
    only signal was a per-request WARNING buried between retries. The obvious
    repair -- shout on every request -- is worse than the disease: it turns the
    journal into noise and the real signal gets read even less.

    So the contract is: a new fault always speaks immediately, an unchanged
    fault repeats at most once per interval, and a recovery is reported once.
    Keys are caller-supplied, so a fault whose *identity* changed (a different
    set of dead models) is treated as new rather than suppressed.
    """

    def __init__(self, interval: float):
        self._interval = interval
        self._emitted: Dict[str, float] = {}
        self._lock = threading.Lock()

    def should_emit(self, key: str) -> bool:
        now = time.monotonic()
        with self._lock:
            last = self._emitted.get(key)
            if last is not None and now - last < self._interval:
                return False
            self._emitted[key] = now
            return True

    def forget(self, prefix: str) -> None:
        """Drop every key under a prefix, so the next occurrence speaks again."""
        with self._lock:
            for key in [k for k in self._emitted if k.startswith(prefix)]:
                del self._emitted[key]


class _DirectAuthState:
    """What the proxy knows about the credential it presents upstream.

    The proxy sends a fixed anonymous bearer token on the OpenAI- and
    Responses-shaped endpoints and discards whatever Authorization the client
    sent, so a 401 there is a verdict on *this service's* credential and on
    nothing the client can act on.
    """

    def __init__(self, ttl: float):
        self._ttl = ttl
        self._lock = threading.Lock()
        self.unauthorized = False
        self.first_at: Optional[float] = None
        self.last_at: Optional[float] = None
        self.last_reason: str = ""
        self.total: int = 0

    def record_unauthorized(self, reason: str) -> None:
        with self._lock:
            now = time.time()
            if not self.unauthorized:
                self.first_at = now
            self.unauthorized = True
            self.last_at = now
            self.last_reason = reason
            self.total += 1

    def record_ok(self) -> None:
        with self._lock:
            self.unauthorized = False
            self.first_at = None
            self.last_at = None
            self.last_reason = ""

    def snapshot(self) -> Dict[str, object]:
        with self._lock:
            # Expire on age as well as on a success. Without this the flag would
            # stick on /health for ever whenever traffic happens to stop, which
            # is the same class of permanent lie as the flag not existing.
            fresh_enough = self.last_at is None or (time.time() - self.last_at) <= self._ttl
            unauthorized = bool(self.unauthorized and fresh_enough)
            return {
                "unauthorized": unauthorized,
                "total": self.total,
                "first_at": self.first_at,
                "last_at": self.last_at,
                "last_reason": self.last_reason if unauthorized else "",
            }


_coverage_alert = _RateLimitedAlert(MODEL_COVERAGE_ALERT_INTERVAL_SECONDS)
_direct_auth_alert = _RateLimitedAlert(DIRECT_AUTH_ALERT_INTERVAL_SECONDS)
_direct_auth = _DirectAuthState(DIRECT_AUTH_TTL_SECONDS)

# -----------------------------------------------------------------------------
# curl_cffi Session Pool
# -----------------------------------------------------------------------------
_session_pool: Dict[str, "SessionType"] = {}
_session_pool_lock = threading.Lock()
SessionType = None  # resolved at first use

def _get_session(endpoint: str):
    global SessionType
    if SessionType is None:
        from curl_cffi.requests import Session as SessionType
    with _session_pool_lock:
        if endpoint not in _session_pool:
            kwargs = {}
            if not ENABLE_HTTP2:
                from curl_cffi import CurlHttpVersion
                kwargs["http_version"] = CurlHttpVersion.V1_1
            _session_pool[endpoint] = SessionType(**kwargs)
        return _session_pool[endpoint]

def create_fresh_session(is_stream: bool):
    global SessionType
    if SessionType is None:
        from curl_cffi.requests import Session as SessionType
    kwargs = {}
    if not ENABLE_HTTP2:
        from curl_cffi import CurlHttpVersion
        kwargs["http_version"] = CurlHttpVersion.V1_1
    return SessionType(**kwargs)

def _close_all_sessions():
    with _session_pool_lock:
        for ep, sess in _session_pool.items():
            try:
                sess.close()
            except Exception:
                pass
        _session_pool.clear()

_discovery_stop = threading.Event()

# -----------------------------------------------------------------------------
# Request Queue (drains during rotation)
# -----------------------------------------------------------------------------
_rotation_in_progress = threading.Event()
_request_drain_event = asyncio.Event()
_request_drain_event.set()

async def wait_for_rotation_drain():
    if _rotation_in_progress.is_set():
        await asyncio.wait_for(_request_drain_event.wait(), timeout=15)

def signal_rotation_start():
    _rotation_in_progress.set()
    _request_drain_event.clear()

def signal_rotation_done():
    _rotation_in_progress.clear()
    _request_drain_event.set()

# -----------------------------------------------------------------------------
# Dual-WARP (active/passive tracking)
# -----------------------------------------------------------------------------
_dual_warp = {
    "active_ip": None,
    "standby_ip": None,
    "active_registration": "primary",
}
_dual_warp_lock = threading.Lock()

def swap_warp_registration():
    with _dual_warp_lock:
        _dual_warp["active_registration"] = (
            "standby" if _dual_warp["active_registration"] == "primary" else "primary"
        )
        return _dual_warp["active_registration"]

# -----------------------------------------------------------------------------
# Model pricing reference (USD per 1M tokens)
# -----------------------------------------------------------------------------
MODEL_PRICING = {
    "deepseek-v4-flash-free": {"input_per_1m": 0.15, "output_per_1m": 0.60},
    "mimo-v2.5-free": {"input_per_1m": 0.20, "output_per_1m": 0.80},
    "qwen3.6-plus-free": {"input_per_1m": 0.40, "output_per_1m": 1.20},
    "minimax-m3-free": {"input_per_1m": 0.30, "output_per_1m": 1.00},
    "nemotron-3-ultra-free": {"input_per_1m": 0.25, "output_per_1m": 0.90},
    "ling-3.0-flash-free": {"input_per_1m": 0.15, "output_per_1m": 0.50},
    "laguna-s-2.1-free": {"input_per_1m": 0.20, "output_per_1m": 0.70},
}

_model_usage_lock = threading.Lock()

def track_token_usage(model_name: str, prompt_tokens: int = 0, completion_tokens: int = 0):
    global model_usage_stats
    pricing = MODEL_PRICING.get(model_name, {"input_per_1m": 0.20, "output_per_1m": 0.80})
    prompt_cost = (prompt_tokens / 1_000_000) * pricing["input_per_1m"]
    completion_cost = (completion_tokens / 1_000_000) * pricing["output_per_1m"]
    cost = prompt_cost + completion_cost

    with _model_usage_lock:
        if model_name not in model_usage_stats:
            model_usage_stats[model_name] = {
                "requests": 0, "prompt_tokens": 0, "completion_tokens": 0,
                "total_tokens": 0, "estimated_cost_usd": 0.0
            }
        model_usage_stats[model_name]["requests"] += 1
        model_usage_stats[model_name]["prompt_tokens"] += prompt_tokens
        model_usage_stats[model_name]["completion_tokens"] += completion_tokens
        model_usage_stats[model_name]["total_tokens"] += (prompt_tokens + completion_tokens)
        model_usage_stats[model_name]["estimated_cost_usd"] += cost

    try:
        _db_execute("""
            INSERT INTO model_usage (model_name, requests, prompt_tokens, completion_tokens, total_tokens, estimated_cost_usd)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(model_name) DO UPDATE SET
                requests = requests + excluded.requests,
                prompt_tokens = prompt_tokens + excluded.prompt_tokens,
                completion_tokens = completion_tokens + excluded.completion_tokens,
                total_tokens = total_tokens + excluded.total_tokens,
                estimated_cost_usd = estimated_cost_usd + excluded.estimated_cost_usd,
                updated_at = CURRENT_TIMESTAMP
        """, (model_name, 1, prompt_tokens, completion_tokens, prompt_tokens + completion_tokens, cost))
    except Exception as e:
        log.error(f"Failed to persist metrics to SQLite: {e}")

# -----------------------------------------------------------------------------
# WARP Quality Metrics
# -----------------------------------------------------------------------------
warp_quality_stats = {
    "total_attempts": 0, "successful_rotations": 0, "failed_rotations": 0,
    "last_latency_ms": 0.0, "avg_latency_ms": 0.0
}
_warp_quality_lock = threading.Lock()

def record_warp_rotation(success: bool, latency_ms: float = 0, old_ip: str = "", new_ip: str = ""):
    with _warp_quality_lock:
        warp_quality_stats["total_attempts"] += 1
        if success:
            warp_quality_stats["successful_rotations"] += 1
            warp_quality_stats["last_latency_ms"] = latency_ms
            n = warp_quality_stats["successful_rotations"]
            warp_quality_stats["avg_latency_ms"] = (
                (warp_quality_stats["avg_latency_ms"] * (n - 1) + latency_ms) / n
            )
        else:
            warp_quality_stats["failed_rotations"] += 1
    # Only a verified rotation, and this series was declared and never
    # incremented -- exported as a constant 0.0 while rotations were in fact
    # never succeeding, which is the worst possible shape for a counter: it
    # exists, it is scraped, and it agrees with the bug.
    if success:
        prom_rotation_count.inc()
    try:
        _db_execute(
            "INSERT INTO warp_quality (timestamp, success, latency_ms, old_ip, new_ip) VALUES (?, ?, ?, ?, ?)",
            (time.strftime("%Y-%m-%d %H:%M:%S"), 1 if success else 0, latency_ms, old_ip, new_ip)
        )
    except Exception:
        pass

# -----------------------------------------------------------------------------
# Backoff helper
# -----------------------------------------------------------------------------
def compute_backoff_delay(attempt: int, base: float = 1.0, cap: int = BACKOFF_CAP) -> float:
    return min(base * (2 ** (attempt - 1)), cap) + random.uniform(0.5, 1.5)

# -----------------------------------------------------------------------------
# Jinja2 Templates
# -----------------------------------------------------------------------------
_templates = Jinja2Templates(directory=Path(__file__).parent / "templates")

# -----------------------------------------------------------------------------
model_usage_stats: Dict[str, Dict[str, float]] = {}

# Configuration & Dynamic Discovery
# -----------------------------------------------------------------------------
PORT = int(os.environ.get("OPENCODE_ZEN_PORT", "8000"))
HOST = os.environ.get("OPENCODE_ZEN_HOST", "127.0.0.1")
TARGET_ZEN_BASE = os.environ.get("OPENCODE_ZEN_TARGET_BASE", "https://opencode.ai/zen/v1")
TARGET_ZEN_URL = f"{TARGET_ZEN_BASE}/chat/completions"
TARGET_ZEN_ANTHROPIC_URL = f"{TARGET_ZEN_BASE}/messages"
TARGET_ZEN_RESPONSES_URL = f"{TARGET_ZEN_BASE}/responses"
# Fall back to a local `opencode serve` for ids the direct path refuses. Since
# the 2026-09-16 Zen policy change the direct path answers 403 FreeTierError
# ("can only be used from within OpenCode") for every free id but
# space-bunny-free, so without this the proxy can only ever serve one model.
# The session path reaches the rest. Set to 0 to restore direct-only behaviour.
SESSION_UPSTREAM_ENABLED = os.environ.get("SESSION_UPSTREAM_ENABLED", "1") not in ("0", "false", "no")

MAX_RETRIES_ON_429 = int(os.environ.get("MAX_RETRIES_ON_429", "8"))
INITIAL_BACKOFF = float(os.environ.get("INITIAL_BACKOFF", "1"))
WARP_ROTATOR_URL = os.environ.get("WARP_ROTATOR_URL", "http://127.0.0.1:8001").rstrip("/")
CORS_ALLOW_ORIGINS = [
    origin.strip()
    for origin in os.environ.get("CORS_ALLOW_ORIGINS", "http://127.0.0.1:8000,http://localhost:8000").split(",")
    if origin.strip()
]

metrics = {
    "total_requests": 0,
    "successful_requests": 0,
    "rate_limited_requests": 0,
    "fallback_triggered": 0,
    "discovered_models_count": 0,
    "start_time": time.time(),
    # What the last discovery cycle measured. Seeded to "nothing measured yet"
    # rather than to a flattering default: an empty /v1/models with
    # model_probe_cycles == 0 is the honest state during the first cycle, and
    # /health reads it as unhealthy instead of quietly reporting healthy.
    "model_probe_candidates": 0,
    "model_probe_refused": [],
    "model_probe_refused_reasons": {},
    "model_probe_unprobed": [],
    "model_probe_cycle_at": None,
    "model_probe_cycles": 0,
    "model_probe_cycles_failed": 0,
    "model_probe_error": None,
}

# Candidate ids to probe when the upstream catalog is unavailable. These are never
# advertised: an id reaches /v1/models only after a probe got a 200 for it.
PROBE_CANDIDATE_MODELS = [
    {"id": "deepseek-v4-flash-free", "name": "DeepSeek V4 Flash Free"},
    {"id": "mimo-v2.5-free", "name": "MiMo V2.5 Free"},
    {"id": "qwen3.6-plus-free", "name": "Qwen 3.6 Plus Free"},
    {"id": "minimax-m3-free", "name": "MiniMax M3 Free"},
    {"id": "nemotron-3-ultra-free", "name": "Nemotron 3 Ultra Free"},
]

# The advertised set: only ids a probe has confirmed with a 200. Empty until the
# first probe cycle finishes, which is the honest state.
confirmed_models: List[Dict[str, str]] = []
models_last_probe_ok = False
_discovery_lock = threading.Lock()
# Probe verdicts are cached per model. Without this, discovery re-probes the
# whole candidate set every MODEL_DISCOVERY_INTERVAL seconds, and each probe of
# a session-reachable model enqueues a real, never-awaited generation.
_probe_cache: Dict[str, tuple] = {}
MODEL_PROBE_TTL_SECONDS = float(os.environ.get("MODEL_PROBE_TTL_SECONDS", "1800"))
MODEL_PROBE_RETRY_SECONDS = float(os.environ.get("MODEL_PROBE_RETRY_SECONDS", "600"))

LOG_FORMAT = os.environ.get("LOG_FORMAT", "text").lower()
LOG_LEVEL = os.environ.get("LOG_LEVEL", "INFO").upper()
LOG_LEVEL_VALUE = getattr(logging, LOG_LEVEL, logging.INFO)

if LOG_FORMAT == "json":
    _handler = logging.StreamHandler()
    _handler.setFormatter(JSONFormatter())
    logging.basicConfig(level=LOG_LEVEL_VALUE, handlers=[_handler], force=True)
else:
    logging.basicConfig(
        format="%(asctime)s [%(name)s] %(levelname)s: %(message)s",
        level=LOG_LEVEL_VALUE,
        datefmt="%Y-%m-%d %H:%M:%S",
        force=True,
    )
log = logging.getLogger("zen_server")

@asynccontextmanager
async def lifespan(application: FastAPI):
    global model_usage_stats
    init_db()
    model_usage_stats = load_metrics_from_db()
    _discovery_stop.clear()
    threading.Thread(target=discover_models_task, daemon=True).start()
    yield
    _close_all_sessions()
    _discovery_stop.set()

app = FastAPI(title="OpenCode Zen v3.0 Ultra Resilient Proxy", lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=CORS_ALLOW_ORIGINS,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

def _model_display_name(model_id: str) -> str:
    return model_id.replace("-", " ").title()


def _fetch_model_catalog() -> List[str]:
    """Ids the upstream catalog offers that look like free-tier models.

    This is a candidate list, not an answer: a substring match says nothing
    about whether upstream will actually serve the id.
    """
    req = UrlRequest(
        f"{TARGET_ZEN_BASE}/models",
        headers={"Authorization": "Bearer public", "User-Agent": "Mozilla/5.0"}
    )
    with urlopen(req, timeout=10) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    return [
        m_id
        for m_id in (m.get("id", "") for m in data.get("data", []))
        if m_id and ("free" in m_id.lower() or "zen" in m_id.lower())
    ]




def _probe_via_direct_path(model_id: str) -> tuple[bool, str]:
    """One direct POST to /chat/completions. Served only on HTTP 200.

    Returns (served, reason). The reason is what turns "14 models are dead"
    into an answer: a bare boolean made every refusal indistinguishable from
    every other refusal, so /health could only ever say how many and never why.
    """
    try:
        response = cffi_requests.post(
            TARGET_ZEN_URL,
            json={
                "model": model_id,
                "messages": [{"role": "user", "content": "hi"}],
                "max_tokens": 1,
                "stream": False,
            },
            headers=get_realistic_headers(),
            impersonate="chrome124",
            timeout=MODEL_PROBE_TIMEOUT,
        )
    except Exception as exc:
        log.warning("Direct probe for '%s' failed: %s: %s", model_id, type(exc).__name__, exc)
        return False, f"direct:exception:{type(exc).__name__}"
    if response.status_code == 200:
        return True, "direct:http_200"
    return False, f"direct:http_{response.status_code}"


def probe_model(model_id: str) -> bool:
    """Cached wrapper around the real probe.

    Discovery runs every MODEL_DISCOVERY_INTERVAL seconds and would otherwise
    re-probe the whole candidate set each time. For session-reachable models
    every probe enqueues a real prompt that nobody awaits, so without this the
    proxy generates a full throwaway reply per model every cycle purely to
    re-learn something that has not changed. Positives are trusted for
    MODEL_PROBE_TTL_SECONDS; negatives are retried sooner, since a refusal is
    the one verdict that can become wrong again.

    Cache entries are (verdict, stamped, reason). Only the first two are ever
    consulted for a verdict; the third is carried so the last completed
    discovery cycle can publish why an id was refused without re-probing it.
    """
    cached = _probe_cache.get(model_id)
    if cached is not None:
        verdict, stamped = cached[0], cached[1]
        ttl = MODEL_PROBE_TTL_SECONDS if verdict else MODEL_PROBE_RETRY_SECONDS
        if time.monotonic() - stamped < ttl:
            return verdict

    verdict, reason = _probe_uncached(model_id)
    # Stamped after the probe, not before: a probe can take tens of seconds and
    # that time is not evidence the verdict is still fresh.
    _probe_cache[model_id] = (verdict, time.monotonic(), reason)
    return verdict


def _probe_timeout() -> int:
    """Seconds one probe may take.

    MODEL_PROBE_TIMEOUT is an *enqueue* budget: the old probe only had to get a
    204 back, and 20s was generous. A verifying probe waits for a real
    generation, and a free-tier model that needs longer than that is refused --
    not because it is broken, but because it was not allowed to finish. Scoring
    that as a refusal empties the advertised set, so the verifying budget has
    to be a generation budget. It falls back to the old value only when
    verification is off, where 20s really is all an enqueue needs.
    """
    if zen_session.PROBE_VERIFY_REPLY:
        return MODEL_PROBE_VERIFY_TIMEOUT
    return MODEL_PROBE_TIMEOUT

def _probe_uncached(model_id: str) -> tuple[bool, str]:
    """One real probe, with no caching. See probe_model for the cached entry."""
    served, reason = _probe_via_direct_path(model_id)
    if served:
        return True, reason
    if not SESSION_UPSTREAM_ENABLED:
        return False, reason
    try:
        verdict = zen_session.probe_model(model_id, timeout=_probe_timeout())
    except Exception as exc:
        log.warning("Session probe for '%s' failed: %s: %s", model_id, type(exc).__name__, exc)
        return False, reason
    if not verdict:
        # The probe's own reason is the measured one. `reason` here is whatever
        # the direct path said, which is stale the moment the direct path is not
        # the thing being asked -- publishing it would hide the difference
        # between "the model errored" and "the session never answered".
        return False, verdict.reason or reason
    log.info("Model '%s' is not served directly but is reachable via session upstream.", model_id)
    return True, verdict.reason or "session:reachable"




def confirm_models(candidate_ids: List[str], previously_confirmed: List[Dict[str, str]]) -> List[Dict[str, str]]:
    """Return the ids that may be advertised, having probed them within budget.

    Unconfirmed candidates are probed first. The candidate order is otherwise
    fixed (seed ids, then catalog), so truncating it would starve the tail
    permanently: an id past the cut is never probed, so it is never confirmed,
    so it is never advertised, so the next cycle ranks it the same way again.

    Already-confirmed ids are then re-probed least-recently-probed first. A
    fixed order there was its own starvation: once the unconfirmed candidates
    consumed the budget the confirmed tail was never re-measured at all, so a
    cached positive could never expire. Ordering by probe age guarantees every
    confirmed id eventually gets a second look.

    A truncated cycle keeps what was confirmed before, so a short budget never
    shrinks the advertised set to whatever happened to fit. An id that *was*
    probed and refused is dropped -- that is the whole point of measuring. So
    is one that has vanished from the candidate list entirely: re-adding it
    unconditionally kept retired ids advertised forever.
    """
    confirmed: List[Dict[str, str]] = []
    probed: List[str] = []
    deadline = time.monotonic() + MODEL_PROBE_BUDGET_SECONDS

    already_confirmed = {m["id"] for m in previously_confirmed}
    queue = [m for m in candidate_ids if m not in already_confirmed]
    queue += sorted(
        (m for m in candidate_ids if m in already_confirmed),
        key=lambda m: _probe_cache.get(m, (None, 0.0))[1],
    )

    for model_id in queue:
        if len(probed) >= MODEL_PROBES:
            log.warning(
                "Model probe budget reached after %d id(s); %d candidate(s) left unprobed this cycle.",
                len(probed), len(candidate_ids) - len(probed),
            )
            break
        if time.monotonic() >= deadline:
            log.warning(
                "Model probe time budget of %.0fs reached after %d id(s); %d candidate(s) left unprobed this cycle.",
                MODEL_PROBE_BUDGET_SECONDS, len(probed), len(candidate_ids) - len(probed),
            )
            break
        probed.append(model_id)
        if probe_model(model_id):
            confirmed.append({"id": model_id, "name": _model_display_name(model_id)})

    # Carry over what was confirmed before but not re-probed this cycle -- but
    # only while it is still offered upstream. Re-adding unconditionally kept a
    # retired id advertised for ever, because it was never queued and so never
    # measured.
    probed_set = set(probed)
    confirmed.extend(
        m for m in previously_confirmed
        if m["id"] not in probed_set and m["id"] in set(candidate_ids)
    )
    return confirmed


def run_discovery_cycle() -> None:
    """One discovery + probe cycle. Raises on failure; the caller logs it.

    Records what this cycle actually measured -- candidates, confirmed,
    refused and unprobed, plus why each refusal happened -- because /health
    used to publish only the successes. "1 of 15" and "15 of 15" produced the
    same green.
    """
    global confirmed_models, models_last_probe_ok
    candidates = list(dict.fromkeys(
        [m["id"] for m in PROBE_CANDIDATE_MODELS] + _fetch_model_catalog()
    ))
    # The cache is keyed by upstream-controlled ids that are only ever read,
    # never evicted, so catalog churn grew it without bound. Drop anything the
    # current catalog no longer offers.
    stale = [m for m in _probe_cache if m not in set(candidates)]
    for model_id in stale:
        del _probe_cache[model_id]

    with _discovery_lock:
        previous = list(confirmed_models)
    cycle_started = time.monotonic()
    newly_confirmed = confirm_models(candidates, previous)

    # What this cycle refused, taken from the probe cache entries it just
    # wrote. The timestamp comparison is what separates "measured this cycle
    # and refused" from "cached refusal still inside its retry TTL": the second
    # would otherwise be reported as a dead model on a cycle that never looked.
    refused = sorted(
        mid for mid in candidates
        if _probe_cache.get(mid, (None, 0.0, ""))[0] is False
        and _probe_cache[mid][1] >= cycle_started
    )
    refused_reasons = {mid: _probe_cache[mid][2] for mid in refused}
    confirmed_ids = {m["id"] for m in newly_confirmed}
    # Not confirmed and not measured: the budget stopped short. A different
    # fact from a refusal, and kept apart from it on purpose.
    unprobed = sorted(set(candidates) - confirmed_ids - set(refused))

    with _discovery_lock:
        confirmed_models = newly_confirmed
        # Tightened meaning, and the whole point of the change: a cycle that
        # measured failures is not a successful probe. This flag used to be
        # True after any cycle that did not raise, which is why it read True
        # while 14 of 15 models were refused.
        models_last_probe_ok = not refused
        metrics["discovered_models_count"] = len(newly_confirmed)
        metrics["model_probe_candidates"] = len(candidates)
        metrics["model_probe_refused"] = refused
        metrics["model_probe_refused_reasons"] = refused_reasons
        metrics["model_probe_unprobed"] = unprobed
        metrics["model_probe_cycle_at"] = time.time()
        metrics["model_probe_error"] = None
        metrics["model_probe_cycles"] = metrics.get("model_probe_cycles", 0) + 1
    log.info(
        "Model discovery: %d candidate(s) offered, %d confirmed and advertised, "
        "%d refused, %d left unprobed this cycle.",
        len(candidates), len(newly_confirmed), len(refused), len(unprobed),
    )


def _publish_model_health() -> None:
    """Publish the last cycle's coverage, and shout once if it collapsed.

    Runs once per discovery cycle on the discovery thread -- never per request
    -- so the volume bound is MODEL_DISCOVERY_INTERVAL. Within that, the alert
    itself is deduplicated by the exact set of refused ids and rate-limited by
    MODEL_COVERAGE_ALERT_INTERVAL_SECONDS: a fault that persists says so again
    occasionally, a fault that changes shape says so immediately, and a
    recovery is reported once so nobody has to guess whether it was fixed.
    """
    with _discovery_lock:
        candidates = int(metrics.get("model_probe_candidates", 0))
        confirmed = len(confirmed_models)
        refused = list(metrics.get("model_probe_refused", []))
        unprobed = list(metrics.get("model_probe_unprobed", []))
        reasons = dict(metrics.get("model_probe_refused_reasons", {}))

    coverage = (confirmed / candidates) if candidates else 0.0
    prom_models_confirmed.set(confirmed)
    prom_model_coverage.set(round(coverage, 4))
    for mid, reason in reasons.items():
        prom_probe_failures_total.labels(reason=reason or "unknown").inc()

    lost = len(refused)
    if lost < MODEL_COVERAGE_ALERT_MIN_LOST:
        # Nothing lost. Report the recovery once, not on every quiet cycle.
        if _coverage_alert.should_emit("recovered"):
            log.info(
                "Model coverage restored: %d of %d candidate(s) confirmed and advertised; none refused.",
                confirmed, candidates,
            )
        return

    signature = f"lost:{confirmed}/{candidates}:" + ",".join(refused[:MODEL_HEALTH_MAX_IDS])
    if not _coverage_alert.should_emit(signature):
        return
    status = "unhealthy" if confirmed == 0 else "degraded"
    prom_coverage_alert_total.labels(status=status).inc()
    log.error(
        "MODEL COVERAGE %s: %d of %d candidate(s) probed and refused, %d still advertised "
        "(coverage %.0f%%), %d unprobed. /v1/models advertises %d model(s); /health reports %s. "
        "Refused: %s. Reasons: %s.",
        status.upper(), lost, candidates, confirmed, coverage * 100, len(unprobed),
        confirmed, status,
        ", ".join(refused[:MODEL_HEALTH_MAX_IDS]) or "-",
        redact_for_log({mid: reasons.get(mid, "unknown") for mid in refused[:MODEL_HEALTH_MAX_IDS]}),
    )


def discover_models_task():
    global models_last_probe_ok
    while not _discovery_stop.is_set():
        try:
            run_discovery_cycle()
            _publish_model_health()
        except Exception as e:
            with _discovery_lock:
                models_last_probe_ok = False
                metrics["model_probe_error"] = f"{type(e).__name__}: {e}"
                metrics["model_probe_cycles_failed"] = metrics.get("model_probe_cycles_failed", 0) + 1
            prom_model_coverage.set(0)
            # The advertised set is now stale, which is exactly what
            # models_last_probe_ok means. Say it at error level and rate-limit
            # it: a broken catalog endpoint would otherwise repeat this line
            # every MODEL_DISCOVERY_INTERVAL for as long as it stays broken.
            if _coverage_alert.should_emit("cycle-failed"):
                log.error(
                    "Model discovery cycle failed; %d advertised model(s) are stale and "
                    "/health reports the coverage as unknown: %s: %s",
                    len(confirmed_models), type(e).__name__, e,
                )
            _coverage_alert.forget("lost:")
        _discovery_stop.wait(MODEL_DISCOVERY_INTERVAL)



class FlowContext:
    def __enter__(self):
        global active_flows_count
        with flow_lock:
            active_flows_count += 1
            prom_active_flows.set(active_flows_count)
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        global active_flows_count
        with flow_lock:
            active_flows_count = max(0, active_flows_count - 1)
            prom_active_flows.set(active_flows_count)

class ChatMessage(BaseModel):
    role: str
    content: str

class ChatCompletionRequest(BaseModel):
    model: str = Field(default="deepseek-v4-flash-free")
    messages: List[ChatMessage]
    stream: Optional[bool] = False
    temperature: Optional[float] = 0.7
    max_tokens: Optional[int] = None

def get_realistic_headers() -> Dict[str, str]:
    return {
        "Content-Type": "application/json",
        "Authorization": "Bearer public",
        "Accept": "application/json, text/event-stream, */*",
        "User-Agent": "OpenCode-IP-Rotator/1.0",
    }


SAFE_UPSTREAM_HEADERS = {
    "content-type",
    "retry-after",
    "x-request-id",
    "x-ratelimit-limit",
    "x-ratelimit-remaining",
    "x-ratelimit-reset",
    "cf-ray",
}
SENSITIVE_LOG_KEYS = {"authorization", "api_key", "apikey", "token", "password", "secret"}


def redact_for_log(value):
    if isinstance(value, dict):
        return {
            key: "[redacted]"
            if any(marker in key.lower().replace("-", "_") for marker in SENSITIVE_LOG_KEYS)
            else redact_for_log(item)
            for key, item in value.items()
        }
    if isinstance(value, list):
        return [redact_for_log(item) for item in value]
    if isinstance(value, str) and len(value) > 1000:
        return value[:1000] + "...[truncated]"
    return value


def log_upstream_response(response, model_name: str, endpoint: str, attempt: int, uses_proxy: bool) -> None:
    headers = {
        key: value
        for key, value in response.headers.items()
        if key.lower() in SAFE_UPSTREAM_HEADERS
    }
    log.debug(
        "Upstream response model=%s endpoint=%s attempt=%s status=%s uses_proxy=%s headers=%s",
        model_name,
        endpoint,
        attempt,
        response.status_code,
        uses_proxy,
        headers,
    )


def upstream_rate_limit_response(response, model_name: str) -> JSONResponse:
    category, retry_seconds, payload = classify_upstream_429(response)
    headers = {"X-Rate-Limit-Reason": category}
    if retry_seconds is not None:
        headers["Retry-After"] = str(retry_seconds)
    log.warning(
        "Upstream 429 for model '%s' classified as %s (retry_after=%s); headers=%s payload=%s",
        model_name,
        category,
        retry_seconds,
        {key: value for key, value in response.headers.items() if key.lower() in SAFE_UPSTREAM_HEADERS},
        redact_for_log(payload),
    )
    return JSONResponse(status_code=429, content=payload, headers=headers)

def _error_type(payload) -> str:
    """The upstream error's ``type``, whatever shape the error arrived in.

    ``payload.get("error") or {}`` only rescues None and empty containers. A
    body of ``{"error": "Unauthorized"}`` -- a string, which several gateways
    emit -- made ``error.get(...)`` raise AttributeError, so a real 401 came
    back to the client as a 500 from this proxy's own handler, and the client
    saw a fault it had no way to attribute.
    """
    if not isinstance(payload, dict):
        return "unknown"
    envelope = payload.get("error")
    if isinstance(envelope, dict):
        value = envelope.get("type")
        return str(value) if value else "unknown"
    if isinstance(envelope, str) and envelope:
        return "string_error"
    return "unknown"


def upstream_error_response(response, model_name: str) -> Optional[JSONResponse]:
    """Map a non-429, non-5xx upstream error onto a same-status client response.

    Returns None when the response is not a client error, i.e. it should be
    passed through untouched. Without this, an upstream refusal such as
    HTTP 403 FreeTierError is counted as a successful request and handed to
    the client as HTTP 200 wrapping an error envelope, which hides the refusal
    from both the client and the model-discovery path.
    """
    status = response.status_code
    if status < 400 or status >= 500:
        return None
    try:
        payload = response.json()
    except Exception:
        payload = None
    if not isinstance(payload, dict) or "error" not in payload:
        detail = payload if isinstance(payload, (dict, list)) else {"raw": response.text[:2000]}
        payload = {"error": {"message": f"Upstream HTTP {status}", "type": "upstream_error", "code": status, "detail": detail}}
    log.warning(
        "Upstream HTTP %s for model '%s' (type=%s); passing status through to the client instead of counting a success.",
        status,
        model_name,
        _error_type(payload),
    )
    headers = {}
    reason = response.headers.get("x-ratelimit-reason")
    # Only a 429 is a rate limit. Forwarding this header for a 401 or a 403
    # told the client its credential was quota-limited -- a different problem
    # with a different fix -- and sent clients rotating the wrong knob.
    if reason and status == 429:
        headers["X-Rate-Limit-Reason"] = reason
    retry_after = response.headers.get("retry-after")
    if retry_after:
        headers["Retry-After"] = retry_after
    return JSONResponse(status_code=status, content=payload, headers=headers)


def _client_supplied_credential(raw_request: Request) -> bool:
    """Did the client actually bring a credential of its own?

    The answer decides whose fault an upstream 401 is. ``x-api-key: public`` is
    not the client bringing a credential -- it is this proxy's own fixed token
    standing in for an absent one, so a 401 against it says nothing the client
    can act on.
    """
    for header in ("x-api-key", "authorization"):
        value = raw_request.headers.get(header)
        if value and value.strip() and value.strip().lower() not in ("public", "bearer public"):
            return True
    return False


# Which SDK's wire format an endpoint speaks. Defined here rather than beside
# the serialisers because they are used as default arguments above.
WIRE_CHAT = "chat"
WIRE_ANTHROPIC = "anthropic"
WIRE_RESPONSES = "responses"


async def handle_upstream_unauthorized(
    response,
    model_name: str,
    endpoint: str,
    request_payload: Dict,
    is_stream: bool,
    raw_request: Request,
    wire: str = WIRE_CHAT,
) -> JSONResponse:
    """Answer an upstream 401 by deciding whose fault it is.

    A 401 used to fall past every branch and be handed to the client verbatim,
    counting nothing. That is the worst of the available behaviours: the client
    is told to authenticate, retries for ever, and nothing anywhere records that
    this service is reaching upstream with a credential upstream rejects. It is
    also why a permanently-invalid credential could never escalate -- an expired
    Zen token looks identical to a working proxy as long as nothing writes the
    fact down, and rotation is unreachable from the request path.

    Three verdicts, and the third is the important one:

      * The client sent its own credential -- only reachable on /v1/messages,
        where x-api-key is forwarded. Then the 401 genuinely is the client's and
        passing it through is correct: suppressing it would send a well-behaved
        client refreshing tokens against a fault that is not its own.
      * Otherwise it is this service's credential. Counted in its own counter
        (never rate_limited_requests -- a 401 is not a rate limit), latched on
        /health, and served through the session path first, which authenticates
        as a real opencode client and is the route that has kept this proxy
        alive.
      * If that also fails the client gets 502, never 401. A 401 tells the
        client its credential is bad; a 502 tells it the thing in front of it
        is. Only the first is actionable, so reporting it is exactly how a
        caller ends up refreshing tokens that were never the problem.
    """
    if _client_supplied_credential(raw_request):
        prom_upstream_client_unauthorized_total.labels(endpoint=endpoint).inc()
        log.warning(
            "Upstream HTTP 401 for model '%s' on %s using the client's own credential; "
            "passing it through: the caller supplied it and can act on it.",
            model_name, endpoint,
        )
        passthrough = upstream_error_response(response, model_name)
        if passthrough is not None:
            return passthrough
        return JSONResponse(
            status_code=401,
            content={"error": {"message": "Unauthorized", "type": "unauthorized", "code": 401}},
        )

    metrics["upstream_unauthorized_requests"] = metrics.get("upstream_unauthorized_requests", 0) + 1
    prom_upstream_unauthorized_total.labels(endpoint=endpoint).inc()
    _direct_auth.record_unauthorized(f"{endpoint}:http_401")
    # Rate-limited, not silenced. The real symptom here is intermittent -- some
    # upstream nodes accept the anonymous bearer token and some reject it -- so
    # a fault that only shouts occasionally would be invisible in exactly the
    # window it matters.
    if _direct_auth_alert.should_emit(f"401:{endpoint}"):
        auth = _direct_auth.snapshot()
        log.error(
            "Upstream rejected the credential this proxy presents (HTTP 401, model='%s', "
            "endpoint=%s, total=%d, first_at=%s, last_at=%s, last_reason=%s). The direct "
            "path is not authenticated; requests are being served through the opencode "
            "session path instead, and /health reports it under upstream_auth.",
            model_name, endpoint, auth["total"], auth["first_at"], auth["last_at"], auth["last_reason"],
        )

    served = await session_fallback_response(model_name, request_payload, is_stream, wire)
    if served is not None:
        return served
    return JSONResponse(
        status_code=502,
        content={"error": {
            "message": (
                "Upstream rejected this proxy's credential (HTTP 401) and the session fallback "
                "could not serve the request. This is a gateway fault, not a client one: "
                "retrying with different client credentials will not help."
            ),
            "type": "upstream_unauthorized",
            "code": 502,
        }},
        headers={"Retry-After": "30"},
    )


def _refusal_body(response, limit: int = 8192) -> Optional[Dict[str, Any]]:
    """Return the error envelope of a failed response, or None.

    curl_cffi leaves ``.content`` empty on the streaming path: a streamed
    response never writes the non-stream buffer, so ``.json()`` raises on empty
    bytes. A refusal is small, so read a bounded prefix off the iterator rather
    than giving up -- without this the classifier silently returns False for
    every ``stream: true`` client, which is most of them.
    """
    raw = getattr(response, "content", b"") or b""
    if isinstance(raw, str):
        raw = raw.encode("utf-8", "replace")
    if not raw:
        try:
            collected = bytearray()
            for piece in response.iter_content(chunk_size=1024):
                collected.extend(piece or b"")
                if len(collected) >= limit:
                    break
            raw = bytes(collected)
        except Exception:
            # No byte access at all. Fall back to the parsed accessor rather
            # than giving up: losing the fallback silently on a transport that
            # only exposes .json() is the same failure as the bug above, and it
            # is invisible.
            try:
                body = response.json()
            except Exception:
                return None
            return body if isinstance(body, dict) else None
    if not raw:
        return None
    try:
        body = json.loads(raw.decode("utf-8", "replace"))
    except Exception:
        return None
    return body if isinstance(body, dict) else None


def _error_envelope(body: Dict[str, Any]) -> Dict[str, Any]:
    """Narrow a body to the part that describes an error, never the content.

    Searching the whole payload once made ordinary assistant prose a route
    verdict: a 200 whose reply merely mentioned FreeTierError was discarded and
    re-answered. Only the error envelope may decide this.
    """
    envelope = body.get("error")
    if isinstance(envelope, dict):
        merged = dict(envelope)
        if isinstance(body.get("message"), str):
            merged.setdefault("message", body["message"])
        return merged
    if isinstance(envelope, str):
        return {"message": envelope}
    return {}


def _is_free_tier_refusal(response) -> bool:
    """True when upstream refused because the caller is outside OpenCode.

    This is a verdict on the route, not on the model: the very same id is
    served when the request arrives inside an OpenCode session. Treating it as
    a terminal client error is what reduced this proxy to a single model.

    The policy does not surface with one signature. Measured on this host, the
    same free-tier restriction arrives three ways depending on the model, and
    matching only the first silently left most models unusable:

        403 {"type":"error","error":{"type":"FreeTierError",
             "message":"...can only be used from within OpenCode"}}
        400 {"error":{"type":"server_error","message":"...Model is unavailable."}}
        500 {"type":"error","error":{"type":"error","message":"Internal server error"}}

    Each generates normally through the session upstream, so each is the route
    gate rather than a broken or retired model. Everything else stays a real
    error and must reach the client untouched: a genuine outage answered from
    the session would be both slow and a lie about what happened.
    """
    if response.status_code < 400:
        return False

    body = _refusal_body(response)
    if body is None:
        return False
    envelope = _error_envelope(body)
    if not envelope:
        return False
    text = json.dumps(envelope).lower()
    if "only be used from within opencode" in text or "freetiererror" in text:
        return True
    if "model is unavailable" in text:
        return True

    # The 5xx shape is the vaguest of the three, so it is deliberately the
    # strictest: upstream's own bare text with nothing else attached. Every
    # clause below exists because its absence turned a real outage into a
    # success answered from the session, which is the worst outcome this
    # classifier can produce -- it reports "served" while upstream is down.
    #
    #   * a string error carries no discriminator and no structure; the same
    #     text arrives from a proxy 500 as from the free-tier gate
    #   * `type` is a discriminator, not free text: Anthropic's `api_error` and
    #     `overloaded_error` are outages wearing a familiar-looking message
    #   * anything else in the envelope -- a cause, a detail, a stack -- means
    #     somebody attached a real fault to the message
    #   * ... and the same applies one level up, to siblings on the body
    #     itself, which _error_envelope deliberately drops rather than merges
    if response.status_code >= 500:
        if not isinstance(body.get("error"), dict):
            return False
        message = envelope.get("message")
        if not isinstance(message, str):
            return False
        if message.strip().lower() != "internal server error":
            return False
        if set(envelope) - {"type", "message"}:
            return False
        if str(envelope.get("type", "error")).lower() != "error":
            return False
        if set(body) - {"error", "type", "message"}:
            return False
        # A top-level `type` is the outer frame. The measured refusal carries
        # `"type": "error"` there; a body that names a different class
        # (`api_error`, `overloaded_error`) is contradicting the envelope it
        # wraps, and a contradiction is not the free-tier gate.
        outer_type = body.get("type")
        if outer_type is not None and str(outer_type).lower() != "error":
            return False
        return True
    return False


def _part_text(part) -> str:
    """Text carried by one content part, in either API's spelling.

    The OpenAI chat shape uses ``{"type": "text", "text": ...}``; the Responses
    shape uses ``{"type": "input_text", "text": ...}`` and also emits
    ``output_text``. Matching on the presence of a string ``text`` rather than
    on one literal type keeps this correct for both without a table that goes
    stale the day upstream adds another variant.
    """
    if isinstance(part, str):
        return part
    if not isinstance(part, dict):
        return ""
    text = part.get("text")
    return text if isinstance(text, str) else ""


def _prompt_from_payload(payload: Dict) -> str:
    """Flatten a request body into the plain prompt a session can be asked.

    Both request shapes have to be understood, and reading only ``messages``
    made the Responses endpoint's fallback a silent no-op: ``input`` looked
    like an empty prompt, the helper returned None, and the caller reported the
    original refusal. The feature looked wired up and did nothing.
    """
    if not isinstance(payload, dict):
        return ""

    def collect(messages) -> List[str]:
        parts: List[str] = []
        if not isinstance(messages, list):
            return parts
        for message in messages:
            if isinstance(message, str):
                if message:
                    parts.append(f"user: {message}")
                continue
            if not isinstance(message, dict):
                continue
            role = message.get("role", "user")
            content = message.get("content")
            if isinstance(content, str):
                if content:
                    parts.append(f"{role}: {content}")
            elif isinstance(content, list):
                for part in content:
                    text = _part_text(part)
                    if text:
                        parts.append(f"{role}: {text}")
            elif "text" in message:
                text = _part_text(message)
                if text:
                    parts.append(f"{role}: {text}")
        return parts

    # `messages` first: when a body carries both, that is the chat shape and
    # its field is the authoritative one.
    parts = collect(payload.get("messages"))
    if not parts:
        # The Responses API puts the prompt in `input`, either a bare string or
        # the same array-of-messages form under a different key.
        raw_input = payload.get("input")
        if isinstance(raw_input, str):
            parts = [f"user: {raw_input}"] if raw_input else []
        else:
            parts = collect(raw_input)
    return "\n".join(parts)




def _sse(event: str, data: Dict) -> str:
    return f"event: {event}\ndata: {json.dumps(data)}\n\n"


class _WireShape:
    """Per-endpoint serialisation for the session fallback.

    The fallback synthesises its body from polled text, so it knows the content
    and can emit the shape the calling SDK actually parses. Sending one
    chat-completions body to all three endpoints answers HTTP 200 to a client
    that cannot read the answer -- strictly worse than the 503 it replaced,
    because the client has no way to tell corruption from success.

    Anthropic frames are `event: <name>` plus data; Responses frames likewise.
    Only chat carries the `[DONE]` sentinel, so it is emitted here and nowhere
    else.
    """

    def __init__(self, model: str):
        self.model = model
        self.message_id = f"msg_{uuid.uuid4().hex[:24]}"
        self.response_id = f"resp_{uuid.uuid4().hex[:24]}"

    # -- streaming -------------------------------------------------------
    def open(self):
        raise NotImplementedError

    def delta(self, text: str):
        raise NotImplementedError

    def close(self, final_text: str):
        raise NotImplementedError

    def error(self, message: str):
        raise NotImplementedError

    # -- non-streaming ---------------------------------------------------
    def body(self, text: str) -> Dict:
        raise NotImplementedError


class _ChatWire(_WireShape):
    def open(self):
        return ()

    def delta(self, text):
        return (f"data: {json.dumps({'choices': [{'delta': {'content': text}}]})}\n\n",)

    def close(self, final_text):
        return ("data: [DONE]\n\n",)

    def error(self, message):
        return (f"data: {json.dumps({'error': {'message': message}})}\n\n",
                "data: [DONE]\n\n")

    def body(self, text):
        return {
            "id": f"session-{uuid.uuid4().hex[:12]}",
            "object": "chat.completion",
            "created": int(time.time()),
            "model": self.model,
            "choices": [{"index": 0, "message": {"role": "assistant", "content": text},
                         "finish_reason": "stop"}],
            "usage": {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0},
        }


class _AnthropicWire(_WireShape):
    def open(self):
        return (
            _sse("message_start", {"type": "message_start", "message": {
                "id": self.message_id, "type": "message", "role": "assistant",
                "model": self.model, "content": [], "stop_reason": None,
                "stop_sequence": None,
                "usage": {"input_tokens": 0, "output_tokens": 0}}}),
            _sse("content_block_start", {"type": "content_block_start", "index": 0,
                                         "content_block": {"type": "text", "text": ""}}),
            _sse("ping", {"type": "ping"}),
        )

    def delta(self, text):
        return (_sse("content_block_delta", {"type": "content_block_delta", "index": 0,
                                             "delta": {"type": "text_delta", "text": text}}),)

    def close(self, final_text):
        return (
            _sse("content_block_stop", {"type": "content_block_stop", "index": 0}),
            _sse("message_delta", {"type": "message_delta",
                                   "delta": {"stop_reason": "end_turn", "stop_sequence": None},
                                   "usage": {"output_tokens": 0}}),
            _sse("message_stop", {"type": "message_stop"}),
        )

    def error(self, message):
        return (_sse("error", {"type": "error",
                               "error": {"type": "api_error", "message": message}}),)

    def body(self, text):
        return {
            "id": self.message_id,
            "type": "message",
            "role": "assistant",
            "model": self.model,
            "content": [{"type": "text", "text": text}],
            "stop_reason": "end_turn",
            "stop_sequence": None,
            "usage": {"input_tokens": 0, "output_tokens": 0},
        }


class _ResponsesWire(_WireShape):
    def _item(self, status, content):
        return {"id": self.message_id, "type": "message", "status": status,
                "role": "assistant", "content": content}

    def _envelope(self, status, output):
        return {"type": "response", "id": self.response_id, "object": "response",
                "created_at": int(time.time()), "status": status,
                "model": self.model, "output": output,
                "usage": {"input_tokens": 0, "output_tokens": 0, "total_tokens": 0}}

    def open(self):
        return (
            _sse("response.created", {"type": "response.created",
                                      "response": self._envelope("in_progress", [])}),
            _sse("response.output_item.added", {"type": "response.output_item.added",
                                                "output_index": 0,
                                                "item": self._item("in_progress", [])}),
            _sse("response.content_part.added", {"type": "response.content_part.added",
                                                 "item_id": self.message_id,
                                                 "output_index": 0, "content_index": 0,
                                                 "part": {"type": "output_text", "text": "",
                                                          "annotations": []}}),
        )

    def delta(self, text):
        return (_sse("response.output_text.delta",
                     {"type": "response.output_text.delta", "item_id": self.message_id,
                      "output_index": 0, "content_index": 0, "delta": text}),)

    def close(self, final_text):
        done_part = [{"type": "output_text", "text": final_text, "annotations": []}]
        return (
            _sse("response.output_text.done", {"type": "response.output_text.done",
                                               "item_id": self.message_id, "output_index": 0,
                                               "content_index": 0, "text": final_text}),
            _sse("response.content_part.done", {"type": "response.content_part.done",
                                                "item_id": self.message_id,
                                                "output_index": 0, "content_index": 0,
                                                "part": done_part[0]}),
            _sse("response.output_item.done", {"type": "response.output_item.done",
                                               "output_index": 0,
                                               "item": self._item("completed", done_part)}),
            _sse("response.completed", {"type": "response.completed",
                                        "response": self._envelope(
                                            "completed", [self._item("completed", done_part)])}),
        )

    def error(self, message):
        return (_sse("error", {"type": "error",
                               "error": {"type": "api_error", "message": message}}),)

    def body(self, text):
        part = [{"type": "output_text", "text": text, "annotations": []}]
        return self._envelope("completed", [self._item("completed", part)])


def _wire_shape(wire: str, model: str) -> _WireShape:
    if wire == WIRE_ANTHROPIC:
        return _AnthropicWire(model)
    if wire == WIRE_RESPONSES:
        return _ResponsesWire(model)
    return _ChatWire(model)


async def session_fallback_response(model_name: str, payload: Dict, is_stream: bool,
                                    wire: str = WIRE_CHAT):
    """Serve a direct-path refusal by going through a local opencode session.

    Returns None when the session path cannot serve the request, so the caller
    can fall back to reporting the original upstream error verbatim.
    """
    if not SESSION_UPSTREAM_ENABLED:
        return None

    prompt = _prompt_from_payload(payload)
    if not prompt:
        return None

    loop = asyncio.get_running_loop()
    credited = False

    def credit():
        # Exactly once, and only once the client has actually been given
        # something. It used to fire before the stream body ran at all, so a
        # session fallback that died on its first chunk still counted as a
        # served request -- and `_probe_cache.clear()`, the remedy for the
        # session backend being down, was structurally unreachable on the
        # streaming path because the exception was raised after this function
        # had already returned.
        nonlocal credited
        if credited:
            return
        credited = True
        metrics["successful_requests"] += 1
        prom_requests_success.labels(model=model_name).inc()
        prom_fallback_session_total.labels(model=model_name).inc()
        log.info("Served '%s' via session upstream after a direct-path refusal.", model_name)

    def session_unavailable(reason: str):
        # The session backend is unhealthy, so every cached probe verdict was
        # derived from it and is now suspect. Left in place they would keep
        # reporting "unusable" for the rest of their TTL after a restart.
        log.error("Session fallback unavailable for '%s': %s", model_name, reason)
        _probe_cache.clear()

    shape = _wire_shape(wire, model_name)

    try:
        if is_stream:
            def event_stream():
                produced = False
                try:
                    for frame in shape.open():
                        yield frame
                    collected = []
                    for chunk in zen_session.stream(model_name, prompt):
                        produced = True
                        credit()
                        collected.append(chunk)
                        for frame in shape.delta(chunk):
                            yield frame
                    if not produced:
                        # Ended without text and without raising. Same fault as
                        # SessionUnavailable from the client's point of view.
                        session_unavailable("the session stream ended without producing any content")
                    for frame in shape.close("".join(collected)):
                        yield frame
                except zen_session.SessionUnavailable as exc:
                    log.error("Session stream failed for '%s': %s", model_name, exc)
                    if not produced:
                        session_unavailable(f"the session stream failed before producing any content: {exc}")
                    # Fixed client-facing text. The exception carries the
                    # internal session id and upstream port, and this body
                    # goes straight to whoever called the proxy -- for the
                    # models the direct path refuses, i.e. most of them.
                    for frame in shape.error(SESSION_CLIENT_ERROR):
                        yield frame
                except Exception as exc:
                    # Any other failure must still terminate the SSE stream
                    # cleanly. Letting it propagate aborts the response
                    # mid-flight and the client sees a truncated body with no
                    # error at all. The exception itself goes to the log, not
                    # to the client, for the same reason as above.
                    log.error("Session stream crashed for '%s': %s: %s",
                              model_name, type(exc).__name__, exc)
                    for frame in shape.error(SESSION_CLIENT_ERROR):
                        yield frame

            return StreamingResponse(
                event_stream(),
                media_type="text/event-stream",
                headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
            )

        text = await loop.run_in_executor(
            None, lambda: zen_session.complete(model_name, prompt)
        )
    except zen_session.SessionUnavailable as exc:
        session_unavailable(f"the session backend refused the request: {exc}")
        return None
    except Exception as exc:
        log.error("Session fallback error for '%s': %s: %s", model_name, type(exc).__name__, exc)
        return None

    credit()
    return JSONResponse(content=shape.body(text))



def _last_known_egress_ip() -> str:
    """The egress address the rotator itself last verified.

    Deliberately the rotator's own /status and not this proxy's own IP lookup:
    the pre-image has to come from the same source and the same measuring
    process as the `verified_ip` the rotate call returns, or the two are not
    comparable and "did the address change" silently answers itself yes. The
    local lookup is only a fallback for when /status cannot be read at all.
    """
    status = _fetch_rotator_status()
    ip = (status or {}).get("current_ip") or ""
    if ip:
        return ip
    ip = get_public_ip()
    return ip if ip and ip != "Disconnected" else ""


def rotate_egress(reason: str) -> tuple[bool, Optional[str]]:
    """Request rotation from the service that owns the shared WARP namespace.

    Returns (moved, verified_ip) and deliberately does NOT take the rotator's
    word for it. The rotator answers ``{"status": "success"}`` when its own
    procedure completed; whether the egress address actually changed is a
    different question, and while that procedure has been failing this endpoint
    reported success for every attempt. That fed straight into
    record_warp_rotation(True, ...), which writes a permanent ``success=1`` row
    into sqlite and increments the counter the dashboard draws as a healthy
    rotation -- so the one dataset that could show rotations were broken was
    being written by the code that was broken.

    So the comparison happens here, against the address this process itself
    observed before the call. A rotation that returns the same IP is a failed
    rotation, and is recorded as one.
    """
    old_ip = _last_known_egress_ip()
    try:
        response = cffi_requests.post(f"{WARP_ROTATOR_URL}/rotate", timeout=35)
        data = response.json() if response.headers.get("content-type", "").startswith("application/json") else {}
    except Exception as exc:
        log.warning("Rotator request failed: %s", exc)
        return False, None

    claimed = response.status_code == 200 and data.get("status") == "success"
    verified_ip = data.get("verified_ip") or ""
    if not claimed:
        log.warning(
            "Egress rotation (%s) did not complete: HTTP %s, status=%s.",
            reason, response.status_code, data.get("status"),
        )
        return False, verified_ip or None

    if not verified_ip:
        # A success with nothing to compare against is an unverified success.
        # Counting it would be the same lie with one more word in front.
        log.error(
            "Egress rotation (%s) returned status=success with no verified_ip (old=%s); "
            "recording it as unverified rather than as a rotation.",
            reason, old_ip or "unknown",
        )
        return False, None

    if old_ip and verified_ip == old_ip:
        log.error(
            "Egress rotation (%s) reported success but the egress address did not change "
            "(%s). Recording a failed rotation: the rotation code is the thing that "
            "cannot be trusted to report its own failure.",
            reason, verified_ip,
        )
        return False, verified_ip

    log.info(
        "Egress rotation (%s) verified: %s -> %s.", reason, old_ip or "unknown", verified_ip,
    )
    return True, verified_ip


# The rotator runs as its own systemd unit (see ip-warp-rotator.nix), so this
# process holds its own independent copy of the rotator module. `from rotator
# import rotation_count` binds that copy BY VALUE at import, and nothing in this
# process ever writes it -- the only writers are rotator.py, in the other
# process. So the number was not stale, it was structurally incapable of ever
# changing: `total_rotations` was pinned at 0 for the life of the service while
# the rotator beside it reported thirteen consecutive failures.
#
# The honest number is only obtainable over HTTP, so /health asks for it.
ROTATOR_STATUS_TTL_SECONDS = float(os.environ.get("ROTATOR_STATUS_TTL_SECONDS", "15"))
_rotator_status_cache: Dict[str, Any] = {"stamped_at": 0.0, "data": None, "error": None}
_rotator_status_lock = threading.Lock()


def _fetch_rotator_status() -> Optional[Dict[str, Any]]:
    """GET the rotator's own /status. None when it cannot be reached."""
    try:
        response = cffi_requests.get(f"{WARP_ROTATOR_URL}/status", impersonate="chrome124", timeout=4)
        if response.status_code != 200:
            _rotator_status_cache["error"] = f"HTTP {response.status_code}"
            return None
        payload = response.json()
        if not isinstance(payload, dict):
            _rotator_status_cache["error"] = f"unexpected /status body: {type(payload).__name__}"
            return None
        # Cleared on success, otherwise a single early failure leaves its
        # message attached to every later healthy reading.
        _rotator_status_cache["error"] = None
        return payload
    except Exception as exc:
        _rotator_status_cache["error"] = f"{type(exc).__name__}: {exc}"
        return None


def rotator_status() -> Optional[Dict[str, Any]]:
    """The rotator's /status, briefly cached.

    Cached because /health is scraped by the unit, the container HEALTHCHECK and
    Grafana; the fetch is up to 4 seconds and belongs off the event loop, not on
    the critical path of every probe. The cache is shared with /metrics so
    there is exactly one source of rotation state in this process rather than
    two fetches and a chance of them disagreeing.
    """
    now = time.monotonic()
    with _rotator_status_lock:
        if now - _rotator_status_cache["stamped_at"] < ROTATOR_STATUS_TTL_SECONDS:
            return _rotator_status_cache["data"]
    data = _fetch_rotator_status()
    with _rotator_status_lock:
        _rotator_status_cache["stamped_at"] = time.monotonic()
        _rotator_status_cache["data"] = data
    return data


class EmptyStreamError(Exception):
    """Raised when upstream returns an empty or truncated stream without valid content/tool calls."""
    pass


def _replay_first(gen, first):
    """Re-emit a chunk that was already pulled from `gen`, then the rest."""
    async def _out():
        try:
            yield first
            async for chunk in gen:
                yield chunk
        finally:
            await gen.aclose()
    return _out()


async def _first_stream_chunk(gen) -> bytes:
    """Run a stream generator until its first chunk, before we commit to a 200.

    stream_response is an async generator, so constructing it executes none of
    its body. The `except EmptyStreamError` around `StreamingResponse(gen, ...)`
    therefore never fired: the check ran later, inside starlette's own
    consumption, where nothing catches it. The observable result was 200
    headers followed by a truncated body with no [DONE], a single upstream
    attempt where the retry branch would have made more, and a WARNING claiming
    an IP rotation that no code in this path performs.

    Pulling the first chunk here moves the decision to where the retry loop
    can still act on it. The generator is closed on the way out so the flow
    lease and the upstream session are released rather than left to the
    collector.
    """
    try:
        return await gen.__anext__()
    except StopAsyncIteration as exc:
        await gen.aclose()
        raise EmptyStreamError("Upstream returned an empty response stream") from exc
    except BaseException:
        await gen.aclose()
        raise


async def stream_response(response, model_name: str, session=None) -> AsyncGenerator[bytes, None]:
    loop = asyncio.get_event_loop()
    global active_flows_count

    with flow_lock:
        active_flows_count += 1
        prom_active_flows.set(active_flows_count)
    lease_id = await asyncio.to_thread(acquire_flow_lease)

    async def keep_flow_lease_alive():
        try:
            while True:
                await asyncio.sleep(FLOW_LEASE_HEARTBEAT_SECONDS)
                await asyncio.to_thread(touch_flow_lease, lease_id)
        except asyncio.CancelledError:
            return

    lease_heartbeat = asyncio.create_task(keep_flow_lease_alive())

    chunk_count = 0
    last_raw_line = ""
    # Every upstream line is replayed verbatim, so the blank lines that separate
    # SSE events must stay in the buffer. Dropping them fuses two data frames
    # into one event, and a client parses the pair as a single invalid payload.
    buffered_lines = []
    payload_count = 0
    has_meaningful_content = False

    try:
        def get_next_line(iter_lines):
            try:
                return next(iter_lines)
            except StopIteration:
                return "STOP_ITERATION"
            except Exception as exc:
                log.error(f"[STREAM DEBUG] Upstream socket/connection error for '{model_name}': {type(exc).__name__}: {exc}")
                return "SOCKET_ERROR"

        line_iter = response.iter_lines()

        # Step 1: Buffer up to 10 initial payload lines, or until we confirm
        # non-empty content. Blank lines and ": keep-alive" comments are
        # buffered as well: they carry the event framing, not the payload.
        while payload_count < 10:
            item = await loop.run_in_executor(None, get_next_line, line_iter)
            if item in ("STOP_ITERATION", "SOCKET_ERROR"):
                break

            line = item
            buffered_lines.append(line)
            if not line:
                continue
            raw_text = line.decode("utf-8", errors="ignore").strip()
            if not raw_text or raw_text.startswith(":"):
                continue
            payload_count += 1
            if "content" in raw_text or "tool_calls" in raw_text or "reasoning_content" in raw_text:
                # Check if it's not just an empty choices array
                if '"choices":[]' not in raw_text.replace(" ", ""):
                    has_meaningful_content = True
                    break

        if not has_meaningful_content and payload_count < 4:
            all_buffered = "".join([l.decode("utf-8", errors="ignore") for l in buffered_lines])
            if '"choices":[]' in all_buffered.replace(" ", "") or payload_count == 0:
                # This branch claimed "Triggering IP rotation". Nothing here
                # rotates anything: no rotator call, no signal_rotation_*(), no
                # re-post. The operator read it as the rotation that would
                # eventually happen, which is how a proxy that had never
                # rotated once looked like it was handling rotation failures.
                # What actually happens is the caller catching this and
                # retrying on the same egress; say that instead.
                log.warning(
                    "[STREAM RECOVERY] Upstream returned an empty/truncated stream for '%s' "
                    "(payload_lines=%d); the caller will retry without rotating egress.",
                    model_name, payload_count,
                )
                raise EmptyStreamError("Upstream returned empty response stream")

        # Yield buffered initial lines
        for b_line in buffered_lines:
            if b_line:
                chunk_count += 1
            yield b_line + b"\n"

        # Step 2: Continue streaming remaining lines
        while True:
            item = await loop.run_in_executor(None, get_next_line, line_iter)
            if item == "STOP_ITERATION":
                log.info(f"[STREAM DEBUG] Upstream reached natural StopIteration for '{model_name}'. Total lines: {chunk_count}")
                break
            if item == "SOCKET_ERROR":
                log.warning(f"[STREAM DEBUG] Upstream connection aborted via socket error for '{model_name}'. Lines sent: {chunk_count}")
                break

            line = item
            if line:
                chunk_count += 1
                try:
                    last_raw_line = line.decode("utf-8", errors="ignore")
                except Exception:
                    pass
                yield line + b"\n"
            else:
                yield b"\n"

        log.info(f"Streaming completed successfully for model '{model_name}' ({chunk_count} lines sent).")
        yield b"\ndata: [DONE]\n\n"
    except EmptyStreamError:
        raise
    except GeneratorExit:
        log.warning(f"[STREAM DEBUG] Client (OpenCode) explicitly closed/aborted SSE connection prematurely for '{model_name}' after {chunk_count} lines.")
    except Exception as e:
        log.error(f"Stream exception caught for model '{model_name}': {type(e).__name__}: {e}", exc_info=True)
        yield b"\ndata: [DONE]\n\n"

    finally:
        # CRITICAL: this block must not await. A client disconnect cancels the
        # task that drives this generator, so any `await` here raises
        # CancelledError and every statement after it is skipped -- which leaks
        # active_flows_count by exactly 1 per aborted stream and leaks the
        # sqlite flow lease. Reproduced against starlette 1.3.1 + uvicorn: a
        # client disconnect mid-stream entered this finally, raised
        # CancelledError at the first await, and never released. asyncio.shield
        # does not help; the outer await is still cancelled. Only removing the
        # awaits works.
        #
        # The counter is in-process and has no expiry, so a lost decrement is
        # permanent and must be taken synchronously. The lease row by contrast
        # carries FLOW_LEASE_TTL_SECONDS and is swept by has_active_flow_leases(),
        # so a lost DELETE self-heals. That asymmetry lets the blocking sqlite
        # write run as an independent task instead of stalling the event loop
        # here, while still being unable to strand the rotation gate.
        lease_heartbeat.cancel()
        release_lease_in_background(lease_id)
        with flow_lock:
            active_flows_count = max(0, active_flows_count - 1)
            prom_active_flows.set(active_flows_count)
        if session:
            try:
                session.close()
            except Exception:
                pass

@app.get("/dashboard", response_class=HTMLResponse)
async def dashboard(request: Request):
    return _templates.TemplateResponse(request=request, name="dashboard.html")

@app.get("/metrics-prometheus")
async def metrics_prometheus():
    return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)

@app.post("/api/rotate")
async def manual_rotate():
    signal_rotation_start()
    try:
        started = time.monotonic()
        result, verified_ip = await asyncio.to_thread(rotate_egress, "Manual API trigger")
        record_warp_rotation(result, (time.monotonic() - started) * 1000, new_ip=verified_ip or "")
        if result:
            swap_warp_registration()
            return {"status": "success", "verified_ip": verified_ip}
        # rotate_egress only returns True when the egress address provably
        # changed, so a 503 here means the address did not move -- not that the
        # rotator could not be reached. Those are different faults and the
        # operator needs to be told which one they have.
        raise HTTPException(
            status_code=503,
            detail=(
                "WARP rotator did not complete a verifiable rotation"
                + (f"; egress is still {verified_ip}" if verified_ip else "")
            ),
        )
    finally:
        signal_rotation_done()

@app.get("/metrics")
async def get_metrics():
    uptime = int(time.time() - metrics["start_time"])

    # Always ensure full historical stats from SQLite DB are included
    db_usage = load_metrics_from_db()
    for m_name, m_data in db_usage.items():
        if m_name not in model_usage_stats:
            model_usage_stats[m_name] = m_data
        else:
            # Sync highest values or keep memory in sync with DB
            model_usage_stats[m_name]["requests"] = max(model_usage_stats[m_name]["requests"], m_data["requests"])
            model_usage_stats[m_name]["prompt_tokens"] = max(model_usage_stats[m_name]["prompt_tokens"], m_data["prompt_tokens"])
            model_usage_stats[m_name]["completion_tokens"] = max(model_usage_stats[m_name]["completion_tokens"], m_data["completion_tokens"])
            model_usage_stats[m_name]["total_tokens"] = max(model_usage_stats[m_name]["total_tokens"], m_data["total_tokens"])
            model_usage_stats[m_name]["estimated_cost_usd"] = max(model_usage_stats[m_name]["estimated_cost_usd"], m_data["estimated_cost_usd"])

    # Fetch live data from warp-rotator microservice (offloaded to executor —
    # blocking call). Routed through the shared cache so /health and /metrics
    # cannot disagree about the rotator's state.
    rotator_ip = None
    rotator_location = None
    rotator_history = []
    rotator_fetch_error = None

    loop = asyncio.get_event_loop()
    rdata = await loop.run_in_executor(None, rotator_status)
    rotator_fetch_error = _rotator_status_cache.get("error")

    if rdata:
        rotator_ip = rdata.get("current_ip")
        rotator_history = rdata.get("history", [])
        if rotator_ip:
            def fetch_location():
                return get_ip_location(rotator_ip)
            rotator_location = await loop.run_in_executor(None, fetch_location)

    # The only trustworthy rotation count is the one the rotator reports. There
    # is no local fallback for it, and there must not be: a module-level counter
    # in a different process is a number that can only ever read 0.
    rotator_rotations = (rdata or {}).get("rotations")

    # Fallback: local IP lookup. The IP comes from the proxy's own lookup, which
    # shares the rotator's network namespace but not its state, so it is not
    # proof of what the rotator currently holds.
    rotator_status_source = "rotator"
    if not rotator_ip:
        rotator_status_source = "local_fallback"
        log.warning(
            "Could not read a current egress IP from the warp-rotator at %s (%s). Reporting the "
            "proxy's own IP lookup for display; total_rotations is %s because that lookup "
            "cannot say how many rotations the rotator has performed.",
            WARP_ROTATOR_URL,
            rotator_fetch_error or "no current_ip in the response",
            rotator_rotations if rotator_rotations is not None else "unknown",
        )
        def fetch_local_ip():
            ip = get_public_ip()
            loc = get_ip_location(ip) if ip else {"country": "Unknown", "flag": "🌐"}
            return ip, loc
        rotator_ip, rotator_location = await loop.run_in_executor(None, fetch_local_ip)

    # Fallback: SQLite history
    if not rotator_history:
        rotator_history = load_ip_history_from_db()

    if not rotator_location:
        rotator_location = {"country": "Unknown", "flag": "🌐"}

    return {
        "uptime_seconds": uptime,
        "verified_public_ip": rotator_ip,
        "egress_verification_scope": "shared proxy and WARP network namespace",
        "location": rotator_location,
        "total_rotations": rotator_rotations,
        "rotator_status_source": rotator_status_source,
        "metrics": metrics,
        "active_flows": active_flows_count,
        # Key name is kept for the dashboard's model-count badge; the value is
        # now the confirmed set, i.e. exactly what /v1/models advertises.
        "discovered_models": list(confirmed_models),
        "model_usage": model_usage_stats,
        "ip_history": rotator_history,
        "warp_quality": dict(warp_quality_stats),
        "dual_warp": dict(_dual_warp),
        "rotation_in_progress": _rotation_in_progress.is_set()
    }

def _model_health_snapshot(rotator: Optional[Dict[str, Any]]) -> Dict[str, Any]:
    """What the last discovery cycle actually measured, and the verdict on it.

    Split out of the endpoint so the ladder is testable on its own and so every
    field below is read under one lock acquisition -- /health is scraped by the
    unit, by the container HEALTHCHECK and by Grafana at the same time, and a
    verdict assembled from separately-read fields is a verdict that can
    describe a cycle that never happened.

    `rotator` is the egress rotator's own /status, passed in because the fetch
    blocks for up to 4 seconds and must not run on the event loop. It is part
    of the verdict rather than decoration: the rotator is what moves this
    proxy's egress address, and while it was wedged -- thirteen consecutive
    failures, never once succeeded -- /health reported "healthy" with no
    rotation input anywhere in its calculation. Coverage alone cannot see a
    frozen egress, because a frozen egress still serves every request it
    already has a connection for.

    HTTP status stays 200 for all three states on purpose. The container
    HEALTHCHECK uses `curl -fs`, which turns any non-200 into a restart loop,
    and the unit has no watchdog, so a non-200 would express "this service is
    broken" by making it not run at all. Callers read `status`.
    """
    with _discovery_lock:
        confirmed = len(confirmed_models)
        probe_ok = models_last_probe_ok
        candidates = int(metrics.get("model_probe_candidates", 0))
        refused = list(metrics.get("model_probe_refused", []))
        unprobed = list(metrics.get("model_probe_unprobed", []))
        reasons = dict(metrics.get("model_probe_refused_reasons", {}))
        cycles = int(metrics.get("model_probe_cycles", 0))
        cycle_failed = int(metrics.get("model_probe_cycles_failed", 0))
        cycle_at = metrics.get("model_probe_cycle_at")
        error = metrics.get("model_probe_error")

    # No cycle has completed yet, and nothing is advertised. That is not a
    # healthy proxy, it is a proxy that has not measured anything, and it is
    # precisely the window in which the old "healthy" answer did its damage.
    measured = cycles > 0
    reasons_out: List[str] = []
    if not measured:
        status = "unhealthy"
        reasons_out.append("no model discovery cycle has completed yet")
    elif confirmed == 0:
        status = "unhealthy"
        reasons_out.append("no model is servable; /v1/models advertises none")
    elif refused:
        status = "degraded"
        reasons_out.append(
            f"{len(refused)} of {candidates} candidate model(s) probed and refused"
        )
    else:
        status = "healthy"

    # Rotation is a second, independent axis and can only make the verdict
    # worse. A rotator that is failing is not a detail of a healthy service:
    # it means the one mechanism that changes this proxy's identity is broken,
    # and everything served from here leaves from the same address.
    rotator_state: Dict[str, Any] = {"reachable": rotator is not None}
    if rotator is None:
        rotator_state["error"] = _rotator_status_cache.get("error") or "no response"
        if status == "healthy":
            status = "degraded"
        reasons_out.append(
            "egress rotator status is unknown: this proxy cannot tell whether the egress "
            f"address can still be changed ({rotator_state['error']})"
        )
    else:
        rotator_state.update({
            "status": rotator.get("status"),
            "current_ip": rotator.get("current_ip"),
            "rotations": rotator.get("rotations"),
            "consecutive_failures": rotator.get("consecutive_failures"),
            "last_failure": rotator.get("last_failure"),
            "last_success": rotator.get("last_success"),
        })
        failures = rotator.get("consecutive_failures") or 0
        if rotator.get("status") == "degraded" or failures:
            if status == "healthy":
                status = "degraded"
            reasons_out.append(
                f"egress rotator is degraded: {failures} consecutive rotation failure(s), "
                f"last_success={rotator.get('last_success')}, last_failure={rotator.get('last_failure')}. "
                "The egress address is not moving, so every request leaves from the same IP."
            )

    if not probe_ok:
        reasons_out.append("the advertised model list is stale: the last probe cycle did not measure a clean result")
    if error:
        reasons_out.append(f"last discovery cycle error: {error}")
    if cycle_failed:
        reasons_out.append(f"{cycle_failed} discovery cycle(s) have failed")

    auth = _direct_auth.snapshot()
    if auth["unauthorized"]:
        # Surfaced in status_reasons but deliberately not allowed to move the
        # ladder: a 401 marks the credential this proxy presents as suspect,
        # and the session path still answers through it. Folding it in would
        # report a total outage on evidence of a partial one.
        reasons_out.append(
            f"upstream rejected the proxy's own credential {auth['total']} time(s), "
            f"last {auth['last_reason']}; requests are being served through the session path instead"
        )

    coverage = (confirmed / candidates) if candidates else 0.0
    return {
        "status": status,
        "status_reasons": reasons_out,
        "uptime_seconds": int(time.time() - metrics["start_time"]),
        "active_flows": active_flows_count,
        "total_rotations": (rotator or {}).get("rotations"),
        "rotator": rotator_state,
        "models_confirmed": confirmed,
        "models_last_probe_ok": probe_ok,
        "model_coverage": {
            "confirmed": confirmed,
            "candidates": candidates,
            "refused": len(refused),
            "unprobed": len(unprobed),
            "coverage_ratio": round(coverage, 4),
            "probe_cycles": cycles,
            "probe_cycles_failed": cycle_failed,
            "last_probe_at": cycle_at,
        },
        # Counts are exact; only the enumeration is bounded. Reporting how many
        # and not which is how this endpoint managed to be useless for hours.
        "models_refused": refused[:MODEL_HEALTH_MAX_IDS],
        "models_refused_reasons": reasons or {},
        "models_unprobed": unprobed[:MODEL_HEALTH_MAX_IDS],
        "upstream_auth": auth,
        "warp_quality": dict(warp_quality_stats),
    }


@app.get("/health")
async def health():
    ip = get_public_ip()
    prom_warp_health.set(1 if ip and ip != "Disconnected" else 0)
    db_ok = False
    try:
        _db_execute("SELECT 1")
        db_ok = True
    except Exception:
        # The database is reported, not acted on. It used to be the only input
        # to `status`, so an unreachable SQLite file was the single condition
        # that could make this proxy report itself broken -- while everything
        # that actually decides whether it can serve was ignored.
        log.warning("Metrics database unreachable; reporting coverage-derived health.", exc_info=True)
    loop = asyncio.get_event_loop()
    rotator = await loop.run_in_executor(None, rotator_status)
    snapshot = _model_health_snapshot(rotator)
    snapshot["database"] = "connected" if db_ok else "unreachable"
    if not db_ok and snapshot["status"] == "healthy":
        # A broken database costs history, not serving. Reported honestly, not
        # promoted into a verdict that would hide the coverage numbers.
        snapshot["status_reasons"].append("metrics database is unreachable; usage history is not being recorded")
    return snapshot

@app.get("/v1/models")
async def list_models():
    with _discovery_lock:
        advertised = list(confirmed_models)
    return {
        "object": "list",
        "data": [
            {
                "id": m["id"],
                "object": "model",
                "created": 1700000000,
                "owned_by": "opencode"
            }
            for m in advertised
        ]
    }

@app.post("/v1/chat/completions")
async def chat_completions(raw_request: Request):
    metrics["total_requests"] += 1
    prom_requests_total.labels(model="chat", endpoint="chat_completions").inc()
    await wait_for_rotation_drain()

    start_time = time.time()
    try:
        payload = await raw_request.json()
    except Exception:
        payload = {}

    current_model = payload.get("model", "deepseek-v4-flash-free")
    is_stream = payload.get("stream", False)
    log.info(f"Received request for model '{current_model}' (Stream: {is_stream} | Has Tools: {'tools' in payload})")

    headers = get_realistic_headers()
    for k, v in raw_request.headers.items():
        if k.lower().startswith("x-opencode-"):
            headers[k] = v

    for attempt in range(1, MAX_RETRIES_ON_429 + 1):
        try:
            await asyncio.sleep(random.uniform(0.1, 0.3))
            proxies = get_next_outbound_proxy()
            session = create_fresh_session(is_stream) if is_stream else _get_session("chat")
            response = session.post(
                TARGET_ZEN_URL,
                json=payload,
                headers=headers,
                impersonate="chrome124",
                stream=is_stream,
                proxies=proxies,
                timeout=STREAM_TIMEOUT if is_stream else 120
            )
            log_upstream_response(response, current_model, "chat_completions", attempt, proxies is not None)

            if response.status_code == 429:
                # Count after the classifier has run, not before: it reads the
                # response body and stream, so counting first turned any raise
                # inside it into "this was a rate limit" plus a 500 from our own
                # handler -- a request counted and answered by two truths.
                rate_limited = upstream_rate_limit_response(response, current_model)
                metrics["rate_limited_requests"] += 1
                prom_requests_rate_limited.labels(model=current_model).inc()
                return rate_limited

            if response.status_code == 401:
                return await handle_upstream_unauthorized(
                    response, current_model, "chat_completions", payload, is_stream, raw_request,
                )

            # A free-tier refusal is about the route, not the model. Serve it
            # through a local opencode session before reporting it to the client,
            # otherwise this proxy can only ever offer space-bunny-free.
            #
            # This runs BEFORE the >= 500 guard on purpose. One of the three
            # measured refusal shapes is a bare 500, so retrying first meant that
            # shape could never reach the fallback: 8 attempts and ~129s of
            # backoff before the client got a 503 it should never have seen.
            if _is_free_tier_refusal(response):
                served = await session_fallback_response(current_model, payload, is_stream)
                if served is not None:
                    return served

            if response.status_code >= 500:
                delay = compute_backoff_delay(attempt, INITIAL_BACKOFF)
                log.warning("Upstream HTTP %s for '%s'; retrying without egress rotation in %.2fs.", response.status_code, current_model, delay)
                await asyncio.sleep(delay)
                continue

            upstream_error = upstream_error_response(response, current_model)
            if upstream_error is not None:
                return upstream_error
            metrics["successful_requests"] += 1
            prom_requests_success.labels(model=current_model).inc()
            # A request that came back 200 is evidence against the 401 latch.
            # Without this the flag could only ever be set, so a proxy whose
            # credential works would keep reporting one that does not.
            _direct_auth.record_ok()

            if is_stream:
                try:
                    stream_gen = stream_response(response, current_model, session=session)
                    # Step the generator before handing it to starlette. The
                    # comment this replaces said "pre-verify ... before
                    # committing", but constructing a generator verifies
                    # nothing, so the retry this block encloses was unreachable.
                    first = await _first_stream_chunk(stream_gen)
                except EmptyStreamError:
                    log.warning("Empty stream for '%s' (upstream produced no content); retrying (%s/%s).", current_model, attempt, MAX_RETRIES_ON_429)
                    delay = compute_backoff_delay(attempt, INITIAL_BACKOFF)
                    await asyncio.sleep(delay)
                    continue
                track_token_usage(current_model, prompt_tokens=100, completion_tokens=150)
                return StreamingResponse(
                    _replay_first(stream_gen, first),
                    media_type="text/event-stream",
                    headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no", "Connection": "keep-alive"}
                )
            else:
                with FlowContext():
                    try:
                        res_json = await asyncio.to_thread(response.json)
                        usage = res_json.get("usage", {})
                        track_token_usage(
                            current_model,
                            prompt_tokens=usage.get("prompt_tokens", DEFAULT_PROMPT_TOKENS),
                            completion_tokens=usage.get("completion_tokens", DEFAULT_COMPLETION_TOKENS)
                        )
                        return JSONResponse(content=res_json)
                    except Exception:
                        track_token_usage(current_model, prompt_tokens=DEFAULT_PROMPT_TOKENS, completion_tokens=DEFAULT_COMPLETION_TOKENS)
                        return {
                            "id": f"chatcmpl-zen-resp-{int(time.time())}",
                            "object": "chat.completion",
                            "created": int(time.time()),
                            "model": current_model,
                            "choices": [{"index": 0, "message": {"role": "assistant", "content": response.text}, "finish_reason": "stop"}]
                        }

        except Exception as e:
            log.error(f"[Attempt {attempt}/{MAX_RETRIES_ON_429}] Connection error for model '{current_model}': {type(e).__name__}: {e}")
            if attempt < MAX_RETRIES_ON_429:
                await asyncio.sleep(min(2 ** attempt, BACKOFF_CAP))
            continue

    log.error(f"All {MAX_RETRIES_ON_429} attempts exhausted for model '{current_model}'. Returning 503.")
    return JSONResponse(
        status_code=503,
        content={"error": {"message": f"Upstream unavailable after {MAX_RETRIES_ON_429} attempts. Please retry.", "type": "upstream_error", "code": 503}},
        headers={"Retry-After": "10"}
    )

# -----------------------------------------------------------------------------
# Anthropic API Compatibility Endpoint (/v1/messages)
# -----------------------------------------------------------------------------
@app.post("/v1/messages")
async def anthropic_messages(raw_request: Request):
    metrics["total_requests"] += 1
    prom_requests_total.labels(model="messages", endpoint="anthropic_messages").inc()
    await wait_for_rotation_drain()

    start_time = time.time()
    try:
        body = await raw_request.json()
    except Exception:
        body = {}

    model_name = body.get("model", "deepseek-v4-flash-free")
    is_stream = body.get("stream", False)
    log.info(f"Received Anthropic-format request for model '{model_name}' (Stream: {is_stream})")

    client_api_key = raw_request.headers.get("x-api-key") or ""
    if not client_api_key:
        auth = raw_request.headers.get("authorization", "")
        if auth.startswith("Bearer "):
            client_api_key = auth[7:]

    headers = get_realistic_headers()
    headers["x-api-key"] = client_api_key or "public"

    for k, v in raw_request.headers.items():
        kl = k.lower()
        if kl.startswith("x-opencode-") or kl.startswith("anthropic-"):
            headers[k] = v

    for attempt in range(1, MAX_RETRIES_ON_429 + 1):
        try:
            await asyncio.sleep(random.uniform(0.1, 0.3))
            proxies = get_next_outbound_proxy()
            session = create_fresh_session(is_stream) if is_stream else _get_session("anthropic")
            response = session.post(
                TARGET_ZEN_ANTHROPIC_URL,
                json=body,
                headers=headers,
                impersonate="chrome124",
                stream=is_stream,
                proxies=proxies,
                timeout=STREAM_TIMEOUT if is_stream else 120,
            )
            log_upstream_response(response, model_name, "messages", attempt, proxies is not None)

            if response.status_code == 429:
                # Count after the classifier has run, not before: it reads the
                # response body and stream, so counting first turned any raise
                # inside it into "this was a rate limit" plus a 500 from our own
                # handler -- a request counted and answered by two truths.
                rate_limited = upstream_rate_limit_response(response, model_name)
                metrics["rate_limited_requests"] += 1
                prom_requests_rate_limited.labels(model=model_name).inc()
                return rate_limited

            # Same route verdict as chat_completions: the Anthropic-shaped
            # endpoint had no fallback at all, so every client on @ai-sdk/anthropic
            # still saw the raw refusal for all but space-bunny-free.
            #
            # `body`, not `payload`. This handler parses the request into
            # `body`; `payload` is a local of chat_completions and naming it here
            # raised NameError on the refusal branch of every request to the
            # endpoint the user actually talks to. The endpoint's own
            # `except Exception` swallowed it into the retry loop, so the
            # observable effect was an opaque 503 after MAX_RETRIES_ON_429
            # attempts -- and a branch nobody had ever seen run.
            if response.status_code == 401:
                return await handle_upstream_unauthorized(
                    response, model_name, "anthropic_messages", body, is_stream, raw_request,
                    WIRE_ANTHROPIC,
                )

            if _is_free_tier_refusal(response):
                served = await session_fallback_response(model_name, body, is_stream, WIRE_ANTHROPIC)
                if served is not None:
                    return served

            if response.status_code >= 500:
                delay = compute_backoff_delay(attempt, INITIAL_BACKOFF)
                log.warning("Upstream HTTP %s for '%s'; retrying without egress rotation in %.2fs.", response.status_code, model_name, delay)
                await asyncio.sleep(delay)
                continue
            upstream_error = upstream_error_response(response, model_name)
            if upstream_error is not None:
                return upstream_error

            metrics["successful_requests"] += 1
            prom_requests_success.labels(model=model_name).inc()
            prom_request_duration.labels(model=model_name, endpoint="anthropic_messages").observe(time.time() - start_time)

            if is_stream:
                # Same emptiness check as chat_completions. These two endpoints
                # had no try at all, so an empty upstream stream produced a 200
                # with a truncated body and nothing in the log.
                stream_gen = stream_response(response, model_name, session=session)
                first = await _first_stream_chunk(stream_gen)
                return StreamingResponse(
                    _replay_first(stream_gen, first),
                    media_type="text/event-stream",
                    headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
                )
            else:
                with FlowContext():
                    try:
                        res_json = await asyncio.to_thread(response.json)
                        usage = res_json.get("usage", {})
                        track_token_usage(
                            model_name,
                            prompt_tokens=usage.get("input_tokens", DEFAULT_PROMPT_TOKENS),
                            completion_tokens=usage.get("output_tokens", DEFAULT_COMPLETION_TOKENS),
                        )
                        return JSONResponse(content=res_json)
                    except Exception:
                        track_token_usage(model_name, prompt_tokens=DEFAULT_PROMPT_TOKENS, completion_tokens=DEFAULT_COMPLETION_TOKENS)
                        return JSONResponse(content=response.text)

        except Exception as e:
            log.error(f"[Attempt {attempt}/{MAX_RETRIES_ON_429}] Anthropic endpoint error for model '{model_name}': {type(e).__name__}: {e}")
            if attempt < MAX_RETRIES_ON_429:
                await asyncio.sleep(min(2 ** attempt, BACKOFF_CAP))
            continue

    log.error(f"All {MAX_RETRIES_ON_429} attempts exhausted for Anthropic model '{model_name}'. Returning 503.")
    return JSONResponse(
        status_code=503,
        content={"error": {"message": f"Upstream unavailable after {MAX_RETRIES_ON_429} attempts. Please retry.", "type": "upstream_error", "code": 503}},
        headers={"Retry-After": "10"}
    )

@app.post("/v1/responses")
async def responses_endpoint(raw_request: Request):
    metrics["total_requests"] += 1
    prom_requests_total.labels(model="responses", endpoint="responses").inc()
    await wait_for_rotation_drain()

    start_time = time.time()
    try:
        body = await raw_request.json()
    except Exception:
        body = {}

    model_name = body.get("model", "deepseek-v4-flash-free")
    is_stream = body.get("stream", False)
    log.info(f"Received Responses API request for model '{model_name}' (Stream: {is_stream})")

    headers = get_realistic_headers()
    for k, v in raw_request.headers.items():
        if k.lower().startswith("x-opencode-"):
            headers[k] = v

    for attempt in range(1, MAX_RETRIES_ON_429 + 1):
        try:
            await asyncio.sleep(random.uniform(0.1, 0.3))
            proxies = get_next_outbound_proxy()
            session = create_fresh_session(is_stream) if is_stream else _get_session("responses")
            response = session.post(
                TARGET_ZEN_RESPONSES_URL,
                json=body,
                headers=headers,
                impersonate="chrome124",
                stream=is_stream,
                proxies=proxies,
                timeout=STREAM_TIMEOUT if is_stream else 120,
            )
            log_upstream_response(response, model_name, "responses", attempt, proxies is not None)

            if response.status_code == 429:
                rate_limited = upstream_rate_limit_response(response, model_name)
                metrics["rate_limited_requests"] += 1
                prom_requests_rate_limited.labels(model=model_name).inc()
                return rate_limited

            # `body`, not `payload` -- this handler parses into `body`, and
            # `payload` is a local of chat_completions. See anthropic_messages.
            if response.status_code == 401:
                return await handle_upstream_unauthorized(
                    response, model_name, "responses", body, is_stream, raw_request,
                    WIRE_RESPONSES,
                )

            # Same route verdict as the other two endpoints.
            if _is_free_tier_refusal(response):
                served = await session_fallback_response(model_name, body, is_stream, WIRE_RESPONSES)
                if served is not None:
                    return served

            if response.status_code >= 500:
                delay = compute_backoff_delay(attempt, INITIAL_BACKOFF)
                log.warning("Upstream HTTP %s for '%s'; retrying without egress rotation in %.2fs.", response.status_code, model_name, delay)
                await asyncio.sleep(delay)
                continue

            upstream_error = upstream_error_response(response, model_name)
            if upstream_error is not None:
                return upstream_error

            metrics["successful_requests"] += 1
            prom_requests_success.labels(model=model_name).inc()
            prom_request_duration.labels(model=model_name, endpoint="responses").observe(time.time() - start_time)

            if is_stream:
                stream_gen = stream_response(response, model_name, session=session)
                first = await _first_stream_chunk(stream_gen)
                return StreamingResponse(
                    _replay_first(stream_gen, first),
                    media_type="text/event-stream",
                    headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
                )
            else:
                with FlowContext():
                    try:
                        res_json = await asyncio.to_thread(response.json)
                        return JSONResponse(content=res_json)
                    except Exception:
                        return JSONResponse(content=response.text)

        except Exception as e:
            log.error(f"[Attempt {attempt}/{MAX_RETRIES_ON_429}] Responses endpoint error for model '{model_name}': {type(e).__name__}: {e}")
            if attempt < MAX_RETRIES_ON_429:
                await asyncio.sleep(min(2 ** attempt, BACKOFF_CAP))
            continue

    log.error(f"All {MAX_RETRIES_ON_429} attempts exhausted for Responses model '{model_name}'. Returning 503.")
    return JSONResponse(
        status_code=503,
        content={"error": {"message": f"Upstream unavailable after {MAX_RETRIES_ON_429} attempts. Please retry.", "type": "upstream_error", "code": 503}},
        headers={"Retry-After": "10"}
    )

# Global exception handler for standard error format
@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    log.error(f"Unhandled error on {request.method} {request.url.path}: {exc}")
    return JSONResponse(
        status_code=500,
        content={"error": {"message": "Internal server error", "type": "internal_error", "code": 500}},
    )

@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    return JSONResponse(
        status_code=exc.status_code,
        content={"error": {"message": exc.detail, "type": "http_error", "code": exc.status_code}},
    )

if __name__ == "__main__":
    load_proxy_list()
    log.info(f"Starting OpenCode IP Proxy Server on {HOST}:{PORT}...")
    uvicorn.run(app, host=HOST, port=PORT)
