import ctypes
import ipaddress
import json
import logging
import os
import shutil
import signal
import sqlite3
import subprocess
import sys
import threading
import time
from pathlib import Path
from typing import Any, Dict, List, Optional
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

# -----------------------------------------------------------------------------
# Configuration
# -----------------------------------------------------------------------------
CHECK_ENDPOINT = os.environ.get("WARP_CHECK_ENDPOINT", "https://opencode.ai")
CHECK_INTERVAL = int(os.environ.get("WARP_CHECK_INTERVAL", "15"))
PERIODIC_ROTATION_INTERVAL = int(os.environ.get("WARP_ROTATION_INTERVAL", "300"))

INITIAL_RETRY_DELAY = int(os.environ.get("WARP_RETRY_DELAY", "3"))
MAX_RETRIES = int(os.environ.get("WARP_MAX_RETRIES", "5"))
AUTO_RECYCLE_THRESHOLD = int(os.environ.get("AUTO_RECYCLE_THRESHOLD", "50"))
CUSTOM_OUTBOUND_PROXY = os.environ.get("CUSTOM_OUTBOUND_PROXY", "").strip()

# Proxy Pool Configuration
PROXY_LIST_FILE = os.environ.get("PROXY_LIST_FILE", "/app/data/proxies.txt")
PROXY_LIST_ENV = os.environ.get("PROXY_LIST", "").strip()
_proxy_pool: List[str] = []
_proxy_index = 0
_proxy_lock = threading.Lock()

def load_proxy_list() -> None:
    """Load proxy list from file and environment variable."""
    global _proxy_pool, _proxy_index
    proxies = []
    
    # Load from file
    proxy_file = Path(PROXY_LIST_FILE)
    if proxy_file.exists():
        try:
            with open(proxy_file, "r", encoding="utf-8") as f:
                lines = [line.strip() for line in f if line.strip() and not line.startswith("#")]
                proxies.extend(lines)
        except Exception as e:
            log.error(f"Error reading proxy list file {PROXY_LIST_FILE}: {e}")
    
    # Load from environment variable
    if PROXY_LIST_ENV:
        proxies.extend([p.strip() for p in PROXY_LIST_ENV.split(",") if p.strip()])
    
    # Deduplicate while preserving order
    _proxy_pool = list(dict.fromkeys(proxies))
    _proxy_index = 0
    
    if _proxy_pool:
        log.info(f"Loaded {len(_proxy_pool)} proxies into rotation pool.")
    else:
        log.info("No proxies configured. WARP rotation will be the only IP rotation method.")

def get_next_proxy() -> Optional[Dict[str, str]]:
    """Get the next proxy from the pool in round-robin fashion."""
    global _proxy_index
    with _proxy_lock:
        if not _proxy_pool:
            return None
        proxy_url = _proxy_pool[_proxy_index % len(_proxy_pool)]
        _proxy_index += 1
        return {"http": proxy_url, "https": proxy_url}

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

LOG_FORMAT = os.environ.get("LOG_FORMAT", "text").lower()
if LOG_FORMAT == "json":
    _handler = logging.StreamHandler()
    _handler.setFormatter(JSONFormatter())
    logging.basicConfig(level=logging.INFO, handlers=[_handler])
else:
    logging.basicConfig(
        format="%(asctime)s [%(name)s] %(levelname)s: %(message)s",
        level=logging.INFO,
        datefmt="%Y-%m-%d %H:%M:%S",
    )
log = logging.getLogger("rotator")

rotation_lock = threading.Lock()
active_flows_count = 0
flow_lock = threading.Lock()
_current_ip: Optional[str] = None
rotation_count = 0
# Consecutive rotation failures. A rotation can fail for a long time (Cloudflare
# keeps handing back the same /24) and the per-attempt log lines scroll away, so
# the condition becomes invisible exactly when it needs attention. Counted here
# and surfaced on /health and /status, and reset only by a rotation that is
# verified to have changed the egress network.
_consecutive_rotation_failures = 0
_last_rotation_failure: Optional[str] = None
_last_successful_rotation: Optional[str] = None
FLOW_LEASE_DB_PATH = Path(os.environ.get("METRICS_DB_PATH", "/app/data/metrics.db"))

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
def has_active_flow_leases() -> bool:
    """Read proxy-owned stream leases from the shared metrics database."""
    if not FLOW_LEASE_DB_PATH.exists():
        return False
    try:
        conn = sqlite3.connect(str(FLOW_LEASE_DB_PATH), timeout=5)
        try:
            conn.execute("DELETE FROM active_flow_leases WHERE expires_at <= ?", (time.time(),))
            conn.commit()
            row = conn.execute("SELECT 1 FROM active_flow_leases LIMIT 1").fetchone()
            return row is not None
        finally:
            conn.close()
    except sqlite3.OperationalError as exc:
        # During proxy startup the table may not exist yet; never turn a DB
        # read race into an unguarded rotation.
        if "no such table" not in str(exc).lower():
            log.warning("Unable to inspect active stream leases: %s", exc)
        return True


def is_distinct_network(new_ip: Optional[str], old_ip: Optional[str]) -> bool:
    """True when ``new_ip`` is a usable replacement address for ``old_ip``.

    An unparseable or missing address is never a valid replacement. Addresses
    in different families are always distinct; within a family this compares
    the full address, so a neighbouring address in the same /24 passes here and
    is caught by :func:`network_of` instead.
    """
    if not new_ip or not old_ip:
        return False
    try:
        new_addr = ipaddress.ip_address(new_ip)
        old_addr = ipaddress.ip_address(old_ip)
    except ValueError:
        return False
    if new_addr.version != old_addr.version:
        return True
    return new_addr != old_addr


def network_of(ip: Optional[str]) -> Optional[str]:
    """The egress network an address belongs to: /24 for IPv4, /64 for IPv6.

    Rotation is only worth anything if it moves off the previous egress
    network, which is the granularity Cloudflare hands out and the granularity a
    third party blocks on.
    """
    if not ip:
        return None
    try:
        address = ipaddress.ip_address(ip)
    except ValueError:
        return None
    prefix = 24 if address.version == 4 else 64
    return str(ipaddress.ip_network(f"{address}/{prefix}", strict=False))


def is_distinct_egress(new_ip: Optional[str], old_ip: Optional[str]) -> bool:
    """True when a rotation to ``new_ip`` actually changes the egress network."""
    return bool(
        is_distinct_network(new_ip, old_ip) and network_of(new_ip) != network_of(old_ip)
    )


def get_public_ip() -> Optional[str]:
    """Fetches current public IP using Chrome TLS impersonation."""
    try:
        from curl_cffi import requests
        resp = requests.get("https://api.ipify.org?format=json", impersonate="chrome124", timeout=5)
        if resp.status_code == 200:
            return resp.json().get("ip")
    except Exception:
        try:
            from curl_cffi import requests
            resp = requests.get("https://ifconfig.me/ip", impersonate="chrome124", timeout=5)
            if resp.status_code == 200:
                return resp.text.strip()
        except Exception:
            return None


def get_public_ip_via_proxy(proxy: Dict[str, str]) -> Optional[str]:
    """Fetches current public IP using a specific proxy."""
    try:
        from curl_cffi import requests
        resp = requests.get("https://api.ipify.org?format=json", impersonate="chrome124", timeout=10, proxies=proxy)
        if resp.status_code == 200:
            return resp.json().get("ip")
    except Exception:
        try:
            from curl_cffi import requests
            resp = requests.get("https://ifconfig.me/ip", impersonate="chrome124", timeout=10, proxies=proxy)
            if resp.status_code == 200:
                return resp.text.strip()
        except Exception:
            return None
    return None


ip_history: List[Dict[str, Any]] = []

def get_ip_location(ip: str) -> Dict[str, str]:
    """Fetches country, flag emoji, and location details for a given IP."""
    if not ip:
        return {"country": "Unknown", "countryCode": "UN", "flag": "🌐"}
    try:
        from curl_cffi import requests
        resp = requests.get(f"http://ip-api.com/json/{ip}", impersonate="chrome124", timeout=5)
        if resp.status_code == 200:
            data = resp.json()
            country_code = data.get("countryCode", "UN")
            # Generate flag emoji from country code
            flag = "".join(chr(127397 + ord(c)) for c in country_code) if len(country_code) == 2 else "🌐"
            return {
                "country": data.get("country", "Unknown"),
                "countryCode": country_code,
                "city": data.get("city", ""),
                "flag": flag
            }
    except Exception:
        pass
    return {"country": "Unknown", "countryCode": "UN", "flag": "🌐"}

def is_admin() -> bool:
    if os.name != "nt":
        return True
    try:
        return ctypes.windll.shell32.IsUserAnAdmin() != 0
    except Exception:
        return False

def elevate() -> None:
    if os.name == "nt" and not is_admin():
        log.info("Requesting administrative privileges...")
        params = subprocess.list2cmdline(sys.argv)
        try:
            ctypes.windll.shell32.ShellExecuteW(None, "runas", sys.executable, params, None, 1)
        except Exception as e:
            log.error(f"Failed to elevate: {e}")
        sys.exit()

def get_warp_bin() -> str:
    path = shutil.which("warp-cli")
    if path:
        return path
    candidates = [
        r"C:\Program Files\Cloudflare\Cloudflare WARP\warp-cli.exe",
        r"C:\Program Files (x86)\Cloudflare\Cloudflare WARP\warp-cli.exe",
        "/usr/bin/warp-cli",
        "/usr/local/bin/warp-cli",
        "/bin/warp-cli",
    ]
    for candidate in candidates:
        if os.path.exists(candidate):
            return candidate
    return "warp-cli"

# -----------------------------------------------------------------------------
# WARP Controller with IP Verification & Auto-Recycle Trigger
# -----------------------------------------------------------------------------
def rotate_warp(reason: str = "Triggered", *, force: bool = False) -> bool:
    """Rotate the egress IP, unless an active stream lease defers it.

    ``force`` skips that gate. It exists for the scheduler, which must not be
    starved by a proxy that streams continuously; every other caller keeps the
    default and the existing behaviour.
    """
    global _current_ip, rotation_count
    global _consecutive_rotation_failures, _last_rotation_failure, _last_successful_rotation
    with rotation_lock:
        with flow_lock:
            if not force and (active_flows_count > 0 or has_active_flow_leases()):
                log.info("IP rotation skipped — an active streaming flow lease is in progress.")
                return False

            old_ip = _current_ip or get_public_ip()
            log.info(f"Initiating IP rotation... (Reason: {reason} | Current IP: {old_ip})")

            # Try local WARP CLI rotation first
            warp_bin = get_warp_bin()
            if shutil.which(warp_bin) or os.path.exists(warp_bin):
                max_attempts = 4
                for attempt in range(1, max_attempts + 1):
                    try:
                        log.info(f"WARP rotation attempt {attempt}/{max_attempts}...")
                        subprocess.run([warp_bin, "--accept-tos", "disconnect"], capture_output=True, text=True, timeout=10, check=False)
                        time.sleep(1)

                        subprocess.run([warp_bin, "--accept-tos", "registration", "delete"], capture_output=True, text=True, timeout=10, check=False)
                        time.sleep(1)
                        subprocess.run([warp_bin, "--accept-tos", "registration", "new"], capture_output=True, text=True, timeout=10, check=False)
                        time.sleep(1)

                        res = subprocess.run([warp_bin, "--accept-tos", "connect"], capture_output=True, text=True, timeout=10, check=False)

                        if res.returncode == 0:
                            time.sleep(3)
                            new_ip = get_public_ip()

                            if is_distinct_egress(new_ip, old_ip):
                                _current_ip = new_ip
                                rotation_count += 1
                                loc = get_ip_location(new_ip)

                                timestamp_str = time.strftime("%H:%M:%S", time.localtime())
                                ip_history.append({
                                    "ip": new_ip,
                                    "country": loc.get("country", "Unknown"),
                                    "flag": loc.get("flag", "🌐"),
                                    "timestamp": timestamp_str,
                                    "reason": reason
                                })
                                if len(ip_history) > 20:
                                    ip_history.pop(0)

                                try:
                                    db_path = Path(os.environ.get("METRICS_DB_PATH", "/app/data/metrics.db"))
                                    if db_path.exists():
                                        conn = sqlite3.connect(str(db_path))
                                        cursor = conn.cursor()
                                        cursor.execute(
                                            "INSERT INTO ip_history (ip, country, flag, timestamp, reason) VALUES (?, ?, ?, ?, ?)",
                                            (new_ip, loc.get("country", "Unknown"), loc.get("flag", "🌐"), timestamp_str, reason)
                                        )
                                        conn.commit()
                                        conn.close()
                                except Exception as err:
                                    log.error(f"Failed to write IP rotation to SQLite DB: {err}")

                                log.info(
                                    "WARP IP rotation: %s -> %s %s (%s) (Total Rotations: %d)",
                                    old_ip, new_ip, loc.get("flag"), loc.get("country"), rotation_count,
                                )

                                if rotation_count >= AUTO_RECYCLE_THRESHOLD:
                                    log.warning(f"Auto-recycle threshold reached ({rotation_count}/{AUTO_RECYCLE_THRESHOLD}). Triggering container refresh...")
                                    trigger_container_recycle()

                                if _consecutive_rotation_failures:
                                    log.info(
                                        "Rotation recovered after %d consecutive failure(s).",
                                        _consecutive_rotation_failures,
                                    )
                                _consecutive_rotation_failures = 0
                                _last_rotation_failure = None
                                _last_successful_rotation = timestamp_str

                                return True
                            else:
                                log.warning(
                                    "Attempt %d: assigned IP %s is not a distinct egress network from %s "
                                    "(same address or same /24). Retrying fresh registration...",
                                    attempt, new_ip, old_ip,
                                )
                    except FileNotFoundError:
                        log.error(f"Cloudflare WARP CLI ('{warp_bin}') was not found. Please install Cloudflare WARP and add warp-cli to PATH.")
                        break
                    except Exception as e:
                        log.error(f"Error during WARP rotation attempt {attempt}: {e}")
                        time.sleep(1)
            else:
                log.warning("WARP CLI not available locally. Trying remote rotator service...")

            # Try remote rotator service as fallback
            rotator_endpoints = ["http://warp-rotator:8001/rotate", "http://127.0.0.1:8001/rotate"]
            for endpoint in rotator_endpoints:
                try:
                    req = Request(endpoint, data=b"", headers={"User-Agent": "rotator-fallback"}, method="POST")
                    with urlopen(req, timeout=35) as resp:
                        if resp.status == 200:
                            res_data = json.loads(resp.read().decode("utf-8"))
                            if res_data.get("status") == "success":
                                _current_ip = res_data.get("verified_ip", _current_ip)
                                log.info(f"Rotation via remote rotator service ({endpoint}) successful. Verified IP: {_current_ip}")
                                if _consecutive_rotation_failures:
                                    log.info(
                                        "Rotation recovered after %d consecutive failure(s).",
                                        _consecutive_rotation_failures,
                                    )
                                _consecutive_rotation_failures = 0
                                _last_rotation_failure = None
                                _last_successful_rotation = time.strftime("%H:%M:%S", time.localtime())
                                return True
                except Exception:
                    pass

            # Try proxy rotation as final fallback
            log.warning("WARP and remote rotator unavailable. Attempting proxy rotation...")
            proxy = get_next_proxy()
            if proxy:
                new_ip = get_public_ip_via_proxy(proxy)
                if is_distinct_egress(new_ip, old_ip):
                    _current_ip = new_ip
                    rotation_count += 1
                    loc = get_ip_location(new_ip)

                    timestamp_str = time.strftime("%H:%M:%S", time.localtime())
                    ip_history.append({
                        "ip": new_ip,
                        "country": loc.get("country", "Unknown"),
                        "flag": loc.get("flag", "🌐"),
                        "timestamp": timestamp_str,
                        "reason": f"{reason} (via proxy)"
                    })
                    if len(ip_history) > 20:
                        ip_history.pop(0)

                    log.info(
                        "Proxy IP rotation: %s -> %s %s (%s) (Total Rotations: %d)",
                        old_ip, new_ip, loc.get("flag"), loc.get("country"), rotation_count,
                    )
                    if _consecutive_rotation_failures:
                        log.info(
                            "Rotation recovered after %d consecutive failure(s).",
                            _consecutive_rotation_failures,
                        )
                    _consecutive_rotation_failures = 0
                    _last_rotation_failure = None
                    _last_successful_rotation = timestamp_str
                    return True
                else:
                    log.warning(
                        "Proxy rotation produced %s, which is not a distinct egress network from %s "
                        "(same address or same /24).", new_ip, old_ip,
                    )
            else:
                log.warning("No proxies available for rotation.")

            _consecutive_rotation_failures += 1
            _last_rotation_failure = time.strftime("%Y-%m-%d %H:%M:%S", time.localtime())
            # Escalate as the failure persists. A rotation that cannot change
            # the egress network is not a transient hiccup: Cloudflare can hand
            # back the same /24 indefinitely, and without a rising signal the
            # condition scrolls out of the journal and goes unnoticed.
            if _consecutive_rotation_failures == 1:
                log.error(
                    "All IP rotation methods failed (WARP, remote rotator, proxy). Reason: %s. Egress: %s",
                    reason, old_ip,
                )
            elif _consecutive_rotation_failures % 10 == 0:
                log.error(
                    "IP rotation has now failed %d consecutive times; egress is still %s. "
                    "WARP is returning a non-distinct network and no proxy fallback is configured.",
                    _consecutive_rotation_failures, old_ip,
                )
            return False



def rotation_health() -> Dict[str, object]:
    """Snapshot of rotation health, shared by /health and /status.

    ``consecutive_failures`` is the actionable field: any non-zero value means
    the rotator is not actually moving the egress address, which silently
    defeats the whole point of running it.
    """
    return {
        "current_ip": _current_ip,
        "rotations": rotation_count,
        "consecutive_failures": _consecutive_rotation_failures,
        "last_failure": _last_rotation_failure,
        "last_success": _last_successful_rotation,
    }


def trigger_container_recycle():
    """Triggers self-destruction/recycle script if inside container."""
    try:
        subprocess.Popen(["python3", "manager.py"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception as e:
        log.error(f"Failed to trigger auto-recycle: {e}")

def handle_rate_limit(attempt: int, initial_delay: int, max_retries: int) -> bool:
    delay = initial_delay * (2 ** (attempt - 1))
    log.warning(f"HTTP 429 Rate Limit detected! Retry attempt {attempt}/{max_retries} — Backoff delay: {delay}s")
    time.sleep(delay)
    return rotate_warp(reason=f"HTTP 429 - Attempt {attempt}")

# -----------------------------------------------------------------------------
# Background Monitors
# -----------------------------------------------------------------------------
def health_check_loop(endpoint: str, interval: int, initial_delay: int, max_retries: int, stop_event: threading.Event) -> None:
    log.info(f"Health check monitor started. Endpoint: {endpoint} (Interval: {interval}s)")
    retry_count = 0

    server_error_count = 0
    while not stop_event.is_set():
        try:
            req = Request(endpoint, headers={"User-Agent": "WARP-Guard/1.0"}, method="HEAD")
            with urlopen(req, timeout=10) as resp:
                if resp.status == 200:
                    retry_count = 0
                    server_error_count = 0
        except HTTPError as e:
            if e.code == 429:
                retry_count += 1
                if retry_count <= max_retries:
                    handle_rate_limit(retry_count, initial_delay, max_retries)
                else:
                    log.error(f"Maximum retry attempts ({max_retries}) reached. Pausing health check for 30s.")
                    time.sleep(30)
                    retry_count = 0
                # A 5xx is not a rate limit, so it must not consume the 429
                # retry budget, but it is still an upstream the egress address
                # cannot reach. Treat it as its own condition: log it, and let a
                # sustained run of them trigger a rotation via the same path.
            elif 500 <= e.code < 600:
                # A 5xx is not a rate limit, so it must not consume the 429 retry
                # budget, but it is still an upstream the egress address may not
                # be able to reach. Track it separately and rotate only once it
                # persists, so a single blip does not churn the address.
                server_error_count += 1
                log.warning(
                    "Health check returned HTTP %d (%d/%d); possibly IP-scoped upstream failure.",
                    e.code, server_error_count, max_retries,
                )
                if server_error_count >= max_retries:
                    log.error(
                        "Upstream returned HTTP %d on %d consecutive health checks; forcing a rotation.",
                        e.code, server_error_count,
                    )
                    server_error_count = 0
                    rotate_warp(reason=f"Repeated upstream HTTP {e.code}")
            else:
                log.warning("Health check returned HTTP %d.", e.code)
        except Exception as e:
            log.debug(f"Health check error: {e}")

        stop_event.wait(interval)

def periodic_rotation_loop(interval: int, stop_event: threading.Event) -> None:
    if interval <= 0:
        return

    # An active stream lease must defer a rotation, not cancel it: STREAM_TIMEOUT
    # is 600s against a 300s interval, so a single legitimate stream defers two
    # slots, and under continuous traffic the lease table is never empty. Missed
    # ticks are therefore remembered and serviced once the gate clears, and the
    # scheduler forces one once too many deferrals pile up.
    force_after = max(2, interval // 60)
    pending_rotation = False
    consecutive_deferrals = 0

    log.info(
        f"Periodic IP rotator started. (Interval: {interval}s | Forces rotation after "
        f"{force_after} consecutive deferrals)"
    )
    while not stop_event.is_set():
        if stop_event.wait(interval):
            return

        if has_active_flow_leases():
            consecutive_deferrals += 1
            pending_rotation = True
            log.info(
                "Scheduled IP rotation deferred — an active streaming flow lease is in progress. "
                "(Deferral %d/%d)"
                % (consecutive_deferrals, force_after)
            )
            if consecutive_deferrals >= force_after:
                log.warning(
                    "Scheduled IP rotation deferred %d consecutive times with streaming still "
                    "active; forcing rotation past the flow-lease gate, because a rotation that "
                    "can never run is worse than one that interrupts a stream."
                    % consecutive_deferrals
                )
                rotate_warp(reason="Scheduled Interval (forced)", force=True)
                pending_rotation = False
                consecutive_deferrals = 0
            continue

        if pending_rotation:
            log.info("No active stream lease; servicing the deferred scheduled rotation.")
            rotate_warp(reason="Scheduled Interval (deferred)")
            pending_rotation = False
        else:
            rotate_warp(reason="Scheduled Interval")
        consecutive_deferrals = 0

    if pending_rotation:
        log.warning("Periodic rotator stopping with a deferred IP rotation still unserviced.")

def start_rotator_http_server():
    """Starts a lightweight HTTP server inside warp-rotator container on port 8001 to handle remote rotate requests."""
    try:
        from fastapi import FastAPI
        import uvicorn
        
        rotator_app = FastAPI()
        
        @rotator_app.get("/health")
        def http_health():
            snapshot = rotation_health()
            # A wedged rotator must not report healthy: a 200 that says nothing
            # about a rotation that cannot change the egress address is exactly
            # the failure mode this endpoint exists to make visible.
            return {
                "status": "healthy" if snapshot["consecutive_failures"] == 0 else "degraded",
                **snapshot,
            }

        @rotator_app.post("/rotate")
        def http_rotate():
            success = rotate_warp(reason="Remote HTTP Dashboard Trigger")
            return {"status": "success" if success else "failed", "verified_ip": _current_ip}
        
        @rotator_app.get("/status")
        def http_status():
            return {**rotation_health(), "history": ip_history}

        uvicorn.run(rotator_app, host="0.0.0.0", port=8001, log_level="warning")
    except Exception as e:
        log.error(f"Failed to start rotator HTTP listener: {e}")

def _cleanup_warp():
    warp_bin = get_warp_bin()
    if not shutil.which(warp_bin) and not os.path.exists(warp_bin):
        return
    log.info("Disconnecting WARP and cleaning up...")
    try:
        subprocess.run([warp_bin, "--accept-tos", "disconnect"], capture_output=True, text=True, timeout=10, check=False)
        subprocess.run([warp_bin, "--accept-tos", "registration", "delete"], capture_output=True, text=True, timeout=10, check=False)
    except Exception as e:
        log.warning(f"Error during WARP cleanup: {e}")
    log.info("WARP cleanup complete.")

def main() -> None:
    elevate()
    load_proxy_list()
    global _current_ip
    _current_ip = get_public_ip()
    log.info(f"Starting IP Rotator Node... Initial Verified Public IP: {_current_ip}")

    stop_event = threading.Event()

    def _handle_signal(signum, frame):
        log.warning(f"Received signal {signum}, shutting down rotator...")
        stop_event.set()
        _cleanup_warp()
        sys.exit(0)

    signal.signal(signal.SIGTERM, _handle_signal)
    signal.signal(signal.SIGINT, _handle_signal)

    health_thread = threading.Thread(target=health_check_loop, args=(CHECK_ENDPOINT, CHECK_INTERVAL, INITIAL_RETRY_DELAY, MAX_RETRIES, stop_event), daemon=True)
    periodic_thread = threading.Thread(target=periodic_rotation_loop, args=(PERIODIC_ROTATION_INTERVAL, stop_event), daemon=True)
    http_thread = threading.Thread(target=start_rotator_http_server, daemon=True)

    health_thread.start()
    periodic_thread.start()
    http_thread.start()

    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        log.info("Shutting down Rotator...")
        stop_event.set()
        _cleanup_warp()

if __name__ == "__main__":
    main()
