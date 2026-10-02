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
from typing import AsyncGenerator, Dict, List, Optional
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
from rotator import flow_lock, active_flows_count, get_public_ip, get_ip_location, rotation_count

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
MODEL_PROBE_BUDGET_SECONDS = float(os.environ.get("MODEL_PROBE_BUDGET_SECONDS", "120"))
MODEL_PROBE_TIMEOUT = int(os.environ.get("MODEL_PROBE_TIMEOUT", "20"))
DASHBOARD_REFRESH_INTERVAL = 3
STARTUP_TIME = time.time()
ENABLE_HTTP2 = os.environ.get("ENABLE_HTTP2", "false").lower() in ("true", "1", "yes")
STREAM_TIMEOUT = 600
FLOW_LEASE_TTL_SECONDS = int(os.environ.get("FLOW_LEASE_TTL_SECONDS", "90"))
FLOW_LEASE_HEARTBEAT_SECONDS = int(os.environ.get("FLOW_LEASE_HEARTBEAT_SECONDS", "15"))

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
    "start_time": time.time()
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




def _probe_via_direct_path(model_id: str) -> bool:
    """One direct POST to /chat/completions. True only on HTTP 200."""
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
        return response.status_code == 200
    except Exception as exc:
        log.warning("Direct probe for '%s' failed: %s: %s", model_id, type(exc).__name__, exc)
        return False


def probe_model(model_id: str) -> bool:
    """Cached wrapper around the real probe.

    Discovery runs every MODEL_DISCOVERY_INTERVAL seconds and would otherwise
    re-probe the whole candidate set each time. For session-reachable models
    every probe enqueues a real prompt that nobody awaits, so without this the
    proxy generates a full throwaway reply per model every cycle purely to
    re-learn something that has not changed. Positives are trusted for
    MODEL_PROBE_TTL_SECONDS; negatives are retried sooner, since a refusal is
    the one verdict that can become wrong again.
    """
    cached = _probe_cache.get(model_id)
    if cached is not None:
        verdict, stamped = cached
        ttl = MODEL_PROBE_TTL_SECONDS if verdict else MODEL_PROBE_RETRY_SECONDS
        if time.monotonic() - stamped < ttl:
            return verdict

    verdict = _probe_uncached(model_id)
    # Stamped after the probe, not before: a probe can take tens of seconds and
    # that time is not evidence the verdict is still fresh.
    _probe_cache[model_id] = (verdict, time.monotonic())
    return verdict


def _probe_uncached(model_id: str) -> bool:
    """One real probe, with no caching. See probe_model for the cached entry."""
    if _probe_via_direct_path(model_id):
        return True
    if not SESSION_UPSTREAM_ENABLED:
        return False
    try:
        served = zen_session.probe_model(model_id, timeout=MODEL_PROBE_TIMEOUT)
    except Exception as exc:
        log.warning("Session probe for '%s' failed: %s: %s", model_id, type(exc).__name__, exc)
        return False
    if served:
        log.info("Model '%s' is not served directly but is reachable via session upstream.", model_id)
    return served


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
    """One discovery + probe cycle. Raises on failure; the caller logs it."""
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
    newly_confirmed = confirm_models(candidates, previous)
    with _discovery_lock:
        confirmed_models = newly_confirmed
        models_last_probe_ok = True
        metrics["discovered_models_count"] = len(newly_confirmed)
    log.info(
        "Model discovery: %d candidate(s) offered, %d confirmed and advertised.",
        len(candidates), len(newly_confirmed),
    )


def discover_models_task():
    global models_last_probe_ok
    while not _discovery_stop.is_set():
        try:
            run_discovery_cycle()
        except Exception as e:
            with _discovery_lock:
                models_last_probe_ok = False
            log.warning("Model discovery cycle failed, advertised models are stale: %s: %s", type(e).__name__, e)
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
    error = payload.get("error") or {}
    log.warning(
        "Upstream HTTP %s for model '%s' (type=%s); passing status through to the client instead of counting a success.",
        status,
        model_name,
        error.get("type", "unknown"),
    )
    headers = {}
    reason = response.headers.get("x-ratelimit-reason")
    if reason:
        headers["X-Rate-Limit-Reason"] = reason
    retry_after = response.headers.get("retry-after")
    if retry_after:
        headers["Retry-After"] = retry_after
    return JSONResponse(status_code=status, content=payload, headers=headers)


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
    # strictest: upstream's own text with nothing else attached. A body that
    # also carries a cause, a detail or a stack is a real fault and stays one --
    # otherwise a genuine outage would be answered from the session and
    # reported as a success.
    if response.status_code >= 500:
        message = envelope.get("message")
        if not isinstance(message, str):
            return False
        if message.strip().lower() != "internal server error":
            return False
        return set(envelope) <= {"type", "message"}
    return False


async def session_fallback_response(model_name: str, payload: Dict, is_stream: bool):
    """Serve a direct-path refusal by going through a local opencode session.

    Returns None when the session path cannot serve the request, so the caller
    can fall back to reporting the original upstream error verbatim.
    """
    if not SESSION_UPSTREAM_ENABLED:
        return None

    messages = payload.get("messages") or []
    prompt_parts = []
    for message in messages:
        content = message.get("content")
        if isinstance(content, str) and content:
            prompt_parts.append(f"{message.get('role', 'user')}: {content}")
        elif isinstance(content, list):
            for part in content:
                if isinstance(part, dict) and part.get("type") == "text" and part.get("text"):
                    prompt_parts.append(f"{message.get('role', 'user')}: {part['text']}")
    prompt = "\n".join(prompt_parts)
    if not prompt:
        return None

    loop = asyncio.get_running_loop()
    def credit():
        # Called at each commit point, not once up front: a fallback that
        # fails must not be counted as served, and the streaming branch returns
        # long before the non-stream completion -- counting only after it left
        # every streaming fallback invisible to the one counter this path
        # exists to move.
        metrics["successful_requests"] += 1
        prom_requests_success.labels(model=model_name).inc()
        prom_fallback_session_total.labels(model=model_name).inc()
        log.info("Served '%s' via session upstream after a direct-path refusal.", model_name)

    try:
        if is_stream:
            def event_stream():
                try:
                    for chunk in zen_session.stream(model_name, prompt):
                        yield f"data: {json.dumps({'choices': [{'delta': {'content': chunk}}]})}\n\n"
                    yield "data: [DONE]\n\n"
                except zen_session.SessionUnavailable as exc:
                    log.error("Session stream failed for '%s': %s", model_name, exc)
                    yield f"data: {json.dumps({'error': {'message': str(exc)}})}\n\n"
                    # Without this terminator a client keying completion on
                    # [DONE] treats the stream as still live and blocks to its
                    # own timeout, never surfacing the error above.
                    yield "data: [DONE]\n\n"
                except Exception as exc:
                    # Any other failure must still terminate the SSE stream
                    # cleanly. Letting it propagate aborts the response
                    # mid-flight and the client sees a truncated body with no
                    # error at all.
                    log.error("Session stream crashed for '%s': %s: %s",
                              model_name, type(exc).__name__, exc)
                    yield f"data: {json.dumps({'error': {'message': f'{type(exc).__name__}: {exc}'}})}\n\n"
                    yield "data: [DONE]\n\n"

            credit()
            return StreamingResponse(
                event_stream(),
                media_type="text/event-stream",
                headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
            )

        text = await loop.run_in_executor(
            None, lambda: zen_session.complete(model_name, prompt)
        )
    except zen_session.SessionUnavailable as exc:
        log.error("Session fallback failed for '%s': %s", model_name, exc)
        # The session backend is unhealthy, so every cached probe verdict was
        # derived from it and is now suspect. Left in place they would keep
        # reporting "unusable" for the rest of their TTL after a restart.
        _probe_cache.clear()
        return None
    except Exception as exc:
        log.error("Session fallback error for '%s': %s: %s", model_name, type(exc).__name__, exc)
        return None

    credit()
    return JSONResponse(
        content={
            "id": f"session-{uuid.uuid4().hex[:12]}",
            "object": "chat.completion",
            "created": int(time.time()),
            "model": model_name,
            "choices": [{"index": 0, "message": {"role": "assistant", "content": text}, "finish_reason": "stop"}],
            "usage": {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0},
        }
    )



def rotate_egress(reason: str) -> tuple[bool, Optional[str]]:
    """Request rotation from the service that owns the shared WARP namespace."""
    try:
        response = cffi_requests.post(f"{WARP_ROTATOR_URL}/rotate", timeout=35)
        data = response.json() if response.headers.get("content-type", "").startswith("application/json") else {}
        if response.status_code == 200 and data.get("status") == "success":
            return True, data.get("verified_ip")
        return False, None
    except Exception as exc:
        log.warning("Rotator request failed: %s", exc)
        return False, None

class EmptyStreamError(Exception):
    """Raised when upstream returns an empty or truncated stream without valid content/tool calls."""
    pass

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

        # If stream ended prematurely without producing any meaningful content or tool calls
        if not has_meaningful_content and payload_count < 4:
            all_buffered = "".join([l.decode("utf-8", errors="ignore") for l in buffered_lines])
            if '"choices":[]' in all_buffered.replace(" ", "") or payload_count == 0:
                log.warning(f"[STREAM RECOVERY] Upstream returned empty/truncated stream for '{model_name}'. Triggering IP rotation & raising EmptyStreamError.")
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
        raise HTTPException(status_code=503, detail="WARP rotator did not complete the requested rotation")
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

    # Fetch live data from warp-rotator microservice (offloaded to executor — blocking call)
    rotator_ip = None
    rotator_location = None
    rotator_rotations = rotation_count
    rotator_history = []
    rotator_fetch_error = None

    def fetch_rotator_status():
        nonlocal rotator_fetch_error
        try:
            r = cffi_requests.get(f"{WARP_ROTATOR_URL}/status", impersonate="chrome124", timeout=4)
            if r.status_code == 200:
                return r.json()
            rotator_fetch_error = f"HTTP {r.status_code}"
        except Exception as e:
            rotator_fetch_error = f"{type(e).__name__}: {e}"
        return None

    loop = asyncio.get_event_loop()
    rdata = await loop.run_in_executor(None, fetch_rotator_status)

    if rdata:
        rotator_ip = rdata.get("current_ip")
        rotator_rotations = rdata.get("rotations", rotation_count)
        rotator_history = rdata.get("history", [])
        if rotator_ip:
            def fetch_location():
                return get_ip_location(rotator_ip)
            rotator_location = await loop.run_in_executor(None, fetch_location)

    # Fallback: local IP lookup. The IP comes from the proxy's own lookup, which
    # shares the rotator's network namespace but not its state, so it is not
    # proof of what the rotator currently holds.
    rotator_status_source = "rotator"
    if not rotator_ip:
        rotator_status_source = "local_fallback"
        log.warning(
            "Could not read a current egress IP from the warp-rotator at %s (%s). Reporting the "
            "proxy's own IP lookup instead; total_rotations is %s.",
            WARP_ROTATOR_URL,
            rotator_fetch_error or "no current_ip in the response",
            "the rotator's own count" if rdata else "this process's counter, which may disagree with the rotator",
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

@app.get("/health")
async def health():
    ip = get_public_ip()
    prom_warp_health.set(1 if ip and ip != "Disconnected" else 0)
    db_ok = False
    try:
        _db_execute("SELECT 1")
        db_ok = True
    except Exception:
        pass
    with _discovery_lock:
        models_confirmed = len(confirmed_models)
        models_probe_ok = models_last_probe_ok
    return {
        "status": "healthy" if db_ok else "degraded",
        "database": "connected" if db_ok else "unreachable",
        "uptime_seconds": int(time.time() - metrics["start_time"]),
        "active_flows": active_flows_count,
        "total_rotations": rotation_count,
        # An empty /v1/models list with models_last_probe_ok true is honest; the
        # same empty list with it false means the advertised set is stale.
        "models_confirmed": models_confirmed,
        "models_last_probe_ok": models_probe_ok,
        "warp_quality": dict(warp_quality_stats),
    }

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
                metrics["rate_limited_requests"] += 1
                prom_requests_rate_limited.labels(model=current_model).inc()
                return upstream_rate_limit_response(response, current_model)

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
            prom_request_duration.labels(model=current_model, endpoint="chat_completions").observe(time.time() - start_time)

            if is_stream:
                try:
                    # Pre-verify that the response is not an empty stream before committing to StreamingResponse
                    stream_gen = stream_response(response, current_model, session=session)
                    track_token_usage(current_model, prompt_tokens=100, completion_tokens=150)
                    return StreamingResponse(
                        stream_gen,
                        media_type="text/event-stream",
                        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no", "Connection": "keep-alive"}
                    )
                except EmptyStreamError:
                    log.warning("Empty stream for '%s'; retrying without egress rotation (%s/%s).", current_model, attempt, MAX_RETRIES_ON_429)
                    delay = compute_backoff_delay(attempt, INITIAL_BACKOFF)
                    await asyncio.sleep(delay)
                    continue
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
                metrics["rate_limited_requests"] += 1
                prom_requests_rate_limited.labels(model=model_name).inc()
                return upstream_rate_limit_response(response, model_name)

            # Same route verdict as chat_completions: the Anthropic-shaped
            # endpoint had no fallback at all, so every client on @ai-sdk/anthropic
            # still saw the raw refusal for all but space-bunny-free.
            if _is_free_tier_refusal(response):
                served = await session_fallback_response(model_name, payload, is_stream)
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
                return StreamingResponse(
                    stream_response(response, model_name, session=session),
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
                metrics["rate_limited_requests"] += 1
                prom_requests_rate_limited.labels(model=model_name).inc()
                return upstream_rate_limit_response(response, model_name)

            # Same route verdict as the other two endpoints.
            if _is_free_tier_refusal(response):
                served = await session_fallback_response(model_name, payload, is_stream)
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
                return StreamingResponse(
                    stream_response(response, model_name, session=session),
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
