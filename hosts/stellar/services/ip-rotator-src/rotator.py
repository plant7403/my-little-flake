import ctypes
import ipaddress
import json
import logging
import os
import re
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
#
# This file is a vendored snapshot of opencode-ip-rotator at rev
# 7119447/4e53cd8 (cluster fork, no remote). Changes must be landed upstream
# or they will be silently lost on the next re-pull from the cluster.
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
# IPv6 half of the egress identity. WARP hands out dual-stack tunnels: the IPv4
# side comes from a tiny shared pool (the Spanish pool cycled between two
# addresses for hours) while every fresh registration gets a brand-new IPv6 /64.
# Judging a rotation on IPv4 alone booked those rotations as failures even
# though the address Zen sees had moved.
_current_v6: Optional[str] = None
FLOW_LEASE_DB_PATH = Path(os.environ.get("METRICS_DB_PATH", "/app/data/metrics.db"))

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
def count_active_flow_leases() -> int:
    """Count unexpired proxy-owned stream leases, sweeping expired rows first.

    Returns -1 when the database cannot be read. That stays "busy" so a read
    race can never trigger an unguarded rotation, but the caller can tell a
    genuinely saturated proxy (a real count) apart from a broken gate.
    """
    if not FLOW_LEASE_DB_PATH.exists():
        return 0
    try:
        conn = sqlite3.connect(str(FLOW_LEASE_DB_PATH), timeout=5)
        try:
            conn.execute("DELETE FROM active_flow_leases WHERE expires_at <= ?", (time.time(),))
            conn.commit()
            row = conn.execute("SELECT count(*) FROM active_flow_leases").fetchone()
            return int(row[0])
        finally:
            conn.close()
    except sqlite3.Error as exc:
        # sqlite3.Error is the base class, not OperationalError: a corrupt or
        # truncated metrics.db raises DatabaseError, which is a sibling of
        # OperationalError rather than a subclass. Catching only OperationalError
        # let that escape into the scheduler thread and kill it permanently, so
        # nothing could ever rotate again and /health stayed green forever.
        # During proxy startup the table may not exist yet; never turn a DB
        # read race into an unguarded rotation.
        if "no such table" not in str(exc).lower():
            log.warning("Unable to inspect active stream leases: %s", exc)
        return -1


def has_active_flow_leases() -> bool:
    """Read proxy-owned stream leases from the shared metrics database."""
    return count_active_flow_leases() != 0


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
    """Fetches current public IP using Chrome TLS impersonation.

    When the environment variable ``WARP_SOCKS5_PROXY`` is set (e.g.
    ``socks5://127.0.0.1:40000``), the public IP is fetched through that
    SOCKS5 proxy so that the rotator's egress identity reflects the WARP
    tunnel IP rather than the host's IP.  This is critical when WARP is run
    in ``proxy`` mode: without this switch, ``get_public_ip()`` would always
    return the host's IP and every rotation would fail the distinct-egress
    check.

    When ``WARP_SOCKS5_PROXY`` is not set or empty, the function falls back
    to the original direct-probe behaviour (api.ipify.org / ifconfig.me).
    When it IS set and both SOCKS probes fail, the function returns None
    (fail closed) and never falls through to the direct probe.
    """
    warp_proxy = os.environ.get("WARP_SOCKS5_PROXY", "").strip()
    if warp_proxy:
        try:
            from curl_cffi import requests
            resp = requests.get("https://api.ipify.org?format=json", impersonate="chrome124", timeout=5, proxies={"http": warp_proxy, "https": warp_proxy})
            if resp.status_code == 200:
                return resp.json().get("ip")
        except Exception:
            pass
        try:
            from curl_cffi import requests
            resp = requests.get("https://ifconfig.me/ip", impersonate="chrome124", timeout=5, proxies={"http": warp_proxy, "https": warp_proxy})
            if resp.status_code == 200:
                return resp.text.strip()
        except Exception:
            pass
        # Fail closed: never fall through to the direct probe when SOCKS is
        # configured, otherwise rotation bookkeeping compares WARP IP against
        # host IP and books phantom rotations.
        return None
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


def get_public_ipv6() -> Optional[str]:
    """The IPv6 address the WARP tunnel egresses from, or None.

    Only probed when ``WARP_SOCKS5_PROXY`` is set: without the tunnel this would
    report the host's own address, which is not the egress being rotated.
    """
    warp_proxy = os.environ.get("WARP_SOCKS5_PROXY", "").strip()
    if not warp_proxy:
        return None
    try:
        from curl_cffi import requests
        resp = requests.get(
            "https://api6.ipify.org", impersonate="chrome124", timeout=5,
            proxies={"http": warp_proxy, "https": warp_proxy},
        )
        if resp.status_code == 200:
            candidate = resp.text.strip()
            if ipaddress.ip_address(candidate).version == 6:
                return candidate
    except Exception:
        pass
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


def record_successful_rotation(
    new_ip: Optional[str],
    old_ip: Optional[str],
    reason: str,
    source: str,
    *,
    new_v6: Optional[str] = None,
    old_v6: Optional[str] = None,
) -> bool:
    """Book a rotation, but only if the egress network actually changed.

    Every success path in rotate_warp funnels through here. That is deliberate:
    the fallback paths used to clear ``_consecutive_rotation_failures`` on a
    self-reported ``{"status": "success"}`` payload, so a remote rotator that
    answered "success" without moving the address turned /health green while
    the egress stayed frozen. Nothing else is allowed to clear the counter.

    The egress counts as moved when the IPv4 side left its /24 or the IPv6 side
    left its /64 (the IPv6 pair is only compared when both are known). Returns
    False (and books nothing) when neither did.
    """
    global _current_ip, _current_v6, rotation_count
    global _consecutive_rotation_failures, _last_rotation_failure, _last_successful_rotation
    v4_moved = is_distinct_egress(new_ip, old_ip)
    v6_moved = bool(new_v6 and old_v6 and is_distinct_egress(new_v6, old_v6))
    if not (v4_moved or v6_moved):
        return False

    if v4_moved:
        _current_ip = new_ip
    if new_v6:
        _current_v6 = new_v6
    shown_new = new_ip if v4_moved else new_v6
    shown_old = old_ip if v4_moved else old_v6
    rotation_count += 1
    loc = get_ip_location(shown_new)

    timestamp_str = time.strftime("%H:%M:%S", time.localtime())
    ip_history.append({
        "ip": shown_new,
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
                (shown_new, loc.get("country", "Unknown"), loc.get("flag", "🌐"), timestamp_str, reason)
            )
            conn.commit()
            conn.close()
    except Exception as err:
        log.error(f"Failed to write IP rotation to SQLite DB: {err}")

    log.info(
        "%s: %s -> %s %s (%s) (Total Rotations: %d)",
        source, shown_old, shown_new, loc.get("flag"), loc.get("country"), rotation_count,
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
    # The health cache is now older than the rotation. Update it in place so
    # /status does not report the address we just left as the current egress.
    with _egress_probe_lock:
        _egress_probe_cache.update({
            "stamped_at": time.monotonic(),
            "ip": _current_ip,
            "v6": _current_v6,
            "latency_ms": None,
            "error": None,
        })
    return True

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

_warp_step_timeout = int(os.environ.get("WARP_STEP_TIMEOUT_SECONDS", "30"))
_warp_ready_timeout = int(os.environ.get("WARP_READY_TIMEOUT_SECONDS", "45"))
_warp_ip_probe_timeout = float(os.environ.get("WARP_IP_PROBE_TIMEOUT_SECONDS", "45"))

_last_warp_error = None  # Last CLI/daemon failure, surfaced on /health.


def _warp_output(res: subprocess.CompletedProcess) -> str:
    """Flatten a captured warp-cli result into one log-safe, bounded line."""
    parts = [str(res.stdout or "").strip(), str(res.stderr or "").strip()]
    return " | ".join(p for p in parts if p)[:400]


def _run_warp_cli(warp_bin: str, *args: str, check: bool = False):
    """Run one warp-cli verb with its output logged.

    subprocess.run(capture_output=True) throws away the only diagnostic warp-cli
    produces: every non-zero exit used to be invisible, so four failed attempts
    printed four identical "attempt n/4" lines and nothing else. Callers now get
    stdout, stderr and the return code in the journal.
    """
    global _last_warp_error
    argv = [warp_bin, "--accept-tos", *args]
    try:
        res = subprocess.run(argv, capture_output=True, text=True, timeout=_warp_step_timeout, check=False)
    except subprocess.TimeoutExpired:
        _last_warp_error = f"'warp-cli {' '.join(args)}' timed out after {_warp_step_timeout}s"
        log.warning("warp-cli %s timed out after %ss.", " ".join(args), _warp_step_timeout)
        return None
    except FileNotFoundError:
        _last_warp_error = f"'warp-cli {' '.join(args)}': executable not found at {warp_bin}"
        log.error("warp-cli executable not found at %s.", warp_bin)
        return None

    # Clear the sticky failure on success: callers gate on _last_warp_error, so a
    # value left over from an earlier attempt would wedge every later one shut.
    _last_warp_error = None
    out = _warp_output(res)
    if res.returncode == 0:
        log.info("warp-cli %s -> ok%s", " ".join(args), f": {out}" if out else "")
        return res
    _last_warp_error = f"'warp-cli {' '.join(args)}' exited {res.returncode}: {out or '<no output>'}"
    log.error("warp-cli %s -> exit %d: %s", " ".join(args), res.returncode, out or "<no output>")
    if check:
        raise RuntimeError(_last_warp_error)
    return res


def _warp_registration_missing(warp_bin: str) -> bool:
    res = _run_warp_cli(warp_bin, "registration", "show")
    return res is not None and res.returncode != 0 and "Missing registration" in _warp_output(res)


def _repair_warp_registration(warp_bin: str) -> bool:
    """Recreate a missing registration and reconnect; False when there was nothing to do or it failed."""
    if not _warp_registration_missing(warp_bin):
        return False
    for attempt in range(1, 5):
        res = _run_warp_cli(warp_bin, "registration", "new")
        if res is not None and res.returncode == 0:
            _run_warp_cli(warp_bin, "connect")
            log.warning("WARP registration was missing; recreated.")
            return True
        if attempt < 4:
            time.sleep(10)
    log.error("WARP registration was missing and could not be recreated: %s", _last_warp_error)
    return False


def _warp_daemon_reachable(warp_bin: str) -> bool:
    """True only if warp-cli can actually talk to warp-svc.

    `status` is the cheapest IPC round trip. A dead or socket-less daemon makes it
    fail fast, which lets the caller stop before burning four blind attempts.
    """
    if _run_warp_cli(warp_bin, "status") is None:
        return False
    return _last_warp_error is None


def _wait_for_warp_connected(warp_bin: str, timeout: Optional[int] = None) -> bool:
    """Block until warp-cli reports a connected tunnel. Replaces a fixed sleep(3)."""
    deadline = time.monotonic() + (timeout if timeout is not None else _warp_ready_timeout)
    while True:
        res = _run_warp_cli(warp_bin, "status")
        if res is not None and res.returncode == 0:
            status_line = ""
            for line in f"{res.stdout or ''}\n{res.stderr or ''}".splitlines():
                if "Status update:" in line:
                    status_line = line.strip()
                    break
            # Require a positively connected state. The old predicate only
            # rejected the literal "Disconnected", so "Status update:
            # Connecting" passed it and the caller probed egress while the
            # tunnel was still handshaking -- every rotation attempt failed
            # the distinct-egress check and booked a failure. Note
            # "Disconnected" does NOT contain "Connected" (capital C), so
            # this correctly rejects it too.
            if "Connected" in status_line:
                return True
        if time.monotonic() >= deadline:
            log.error("WARP did not report a connected tunnel within %ss.", _warp_ready_timeout)
            return False
        time.sleep(2)


def _wait_for_egress(old_ip: Optional[str], old_v6: Optional[str], timeout: Optional[float] = None):
    """Poll both address families until the egress moves or the deadline passes.

    Returns ``(new_ip, new_v6)``. ``new_ip`` is the IPv4 address only when it
    left ``old_ip``'s /24, else None; ``new_v6`` is whatever IPv6 address the
    tunnel currently has (or None). The caller books the rotation if either side
    moved. Returns as soon as one family has, so a frozen IPv4 pool no longer
    burns the whole probe window on every attempt.
    """
    deadline = time.monotonic() + (timeout if timeout is not None else _warp_ip_probe_timeout)
    while True:
        new_ip = get_public_ip()
        new_v6 = get_public_ipv6()
        if new_ip and is_distinct_egress(new_ip, old_ip):
            return new_ip, new_v6
        if new_v6 and old_v6 and is_distinct_egress(new_v6, old_v6):
            return None, new_v6
        if time.monotonic() >= deadline:
            return None, new_v6
        time.sleep(2)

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
            # Only the lease table is real cross-process truth here. active_flows_count
            # is never incremented in this module: server.py binds its own int to the
            # name via `from rotator import active_flows_count`, so the copy here is
            # pinned at 0 forever and `active_flows_count > 0` can never be true.
            # Reading the table is also what makes a deferral explainable.
            leases = count_active_flow_leases()
            if not force and leases:
                log.info(
                    "IP rotation skipped — %d active streaming flow lease(s) in progress.", leases
                )
                return False

            old_ip = _current_ip or get_public_ip()
            old_v6 = _current_v6 or get_public_ipv6()
            log.info(f"Initiating IP rotation... (Reason: {reason} | Current IP: {old_ip} | IPv6: {old_v6})")

            # Try local WARP CLI rotation first
            warp_bin = get_warp_bin()
            if shutil.which(warp_bin) or os.path.exists(warp_bin):
                # A dead warp-svc makes every verb fail identically. Probe once up
                # front and stop, instead of replaying the same broken call 4x and
                # reporting it as four independent attempts.
                if not _warp_daemon_reachable(warp_bin):
                    log.error(
                        "WARP CLI cannot reach warp-svc — skipping all %d rotation attempts. Last error: %s",
                        4, _last_warp_error,
                    )
                else:
                    max_attempts = 4
                    for attempt in range(1, max_attempts + 1):
                        try:
                            log.info(f"WARP rotation attempt {attempt}/{max_attempts}...")
                            _run_warp_cli(warp_bin, "disconnect")
                            time.sleep(1)

                            _run_warp_cli(warp_bin, "registration", "delete")
                            time.sleep(1)

                            # Deleting the registration only to fail to recreate it
                            # leaves warp-svc with "registration was none" forever.
                            # If we cannot get a new one, keep what we had.
                            try:
                                _run_warp_cli(warp_bin, "registration", "new", check=True)
                            except RuntimeError:
                                if not _repair_warp_registration(warp_bin):
                                    raise
                            time.sleep(1)

                            res = _run_warp_cli(warp_bin, "connect", check=True)

                            if res is not None:
                                if not _wait_for_warp_connected(warp_bin):
                                    raise RuntimeError(_last_warp_error or "WARP did not connect")
                                # WARP reports "Connected" when the tunnel
                                # handshake completes, but the SOCKS5 proxy
                                # needs a few more seconds to start carrying
                                # traffic. Without this delay the first
                                # get_public_ip() probe fires into a
                                # non-forwarding proxy and times out.
                                time.sleep(5)
                                new_ip, new_v6 = _wait_for_egress(old_ip, old_v6)
                            else:
                                new_ip, new_v6 = None, None

                            if record_successful_rotation(
                                new_ip, old_ip, reason, "WARP IP rotation",
                                new_v6=new_v6, old_v6=old_v6,
                            ):
                                return True
                            log.warning(
                                "Attempt %d: egress did not move (IPv4 %s vs %s, IPv6 %s vs %s). "
                                "Retrying fresh registration...",
                                attempt, new_ip, old_ip, new_v6, old_v6,
                            )
                        except FileNotFoundError:
                            log.error(f"Cloudflare WARP CLI ('{warp_bin}') was not found. Please install Cloudflare WARP and add warp-cli to PATH.")
                            break
                        except Exception as e:
                            log.error(f"Error during WARP rotation attempt {attempt}: {e}")
                            time.sleep(1)
            else:
                log.warning("WARP CLI not available locally. Trying remote rotator service...")

            # Try remote rotator service as fallback. The list must not contain
            # this process's own endpoint: POST /rotate re-enters rotate_warp(),
            # which blocks on the rotation_lock this thread still holds, so every
            # failed rotation stalled 35s waiting on itself before giving up.
            rotator_endpoints = ["http://warp-rotator:8001/rotate"]
            for endpoint in rotator_endpoints:
                try:
                    req = Request(endpoint, data=b"", headers={"User-Agent": "rotator-fallback"}, method="POST")
                    with urlopen(req, timeout=10) as resp:
                        if resp.status == 200:
                            res_data = json.loads(resp.read().decode("utf-8"))
                            if res_data.get("status") == "success":
                                # A remote "success" is a claim, not evidence. Book it
                                # only if the address it reports is a genuinely
                                # different egress network; otherwise it is the same
                                # failure as any other and must leave /health degraded.
                                verified_ip = res_data.get("verified_ip")
                                if record_successful_rotation(
                                    verified_ip, old_ip, reason, f"Remote rotator rotation ({endpoint})"
                                ):
                                    return True
                                log.error(
                                    "Remote rotator %s reported status=success but the egress did not "
                                    "change (%s -> %s); counting it as a failed rotation.",
                                    endpoint, old_ip, verified_ip,
                                )
                except Exception as exc:
                    log.warning("Remote rotator endpoint %s unavailable: %s", endpoint, exc)

            # Try proxy rotation as final fallback
            log.warning("WARP and remote rotator unavailable. Attempting proxy rotation...")
            proxy = get_next_proxy()
            if proxy:
                new_ip = get_public_ip_via_proxy(proxy)
                if record_successful_rotation(new_ip, old_ip, f"{reason} (via proxy)", "Proxy IP rotation"):
                    return True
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



# -----------------------------------------------------------------------------
# Nym VPN exit rotation
# -----------------------------------------------------------------------------
# The opencode *session* path (opencode serve on :3000) never touches the WARP
# SOCKS proxy: it egresses from the host's own route, which with NymVPN up is
# the nym exit. WARP rotation therefore cannot move it. `nym-vpnc reconnect`
# picks a fresh random exit gateway (measured: Kyiv -> Johannesburg in ~5s).
NYM_BIN = os.environ.get("NYM_VPNC_BIN", "nym-vpnc")
NYM_RECONNECT_TIMEOUT = int(os.environ.get("NYM_RECONNECT_TIMEOUT_SECONDS", "60"))
# A reconnect interrupts every connection on the host, so rotations are rate-limited
# here, in the process that owns the tunnel, whatever the caller does.
NYM_MIN_INTERVAL = float(os.environ.get("NYM_ROTATE_MIN_INTERVAL_SECONDS", "30"))
# Own lock: a WARP rotation holds rotation_lock for minutes, and must not block this.
_nym_lock = threading.Lock()
_nym_exit: Optional[str] = None
_nym_rotations = 0
_nym_last_attempt: Optional[float] = None  # monotonic
_nym_last_error: Optional[str] = None
# "State: Connected wg to <entry>:51822 [key] → <exit>:51822 [key]"
_NYM_STATE_CONNECTED = re.compile(r"^State:\s*Connected\b", re.MULTILINE)
_NYM_EXIT = re.compile(r"→\s*(\[[^\]]+\]|[0-9.]+):\d+")


def parse_nym_status(text: str) -> tuple[bool, Optional[str]]:
    """(connected, exit address) read off `nym-vpnc status` output."""
    match = _NYM_EXIT.search(text or "")
    return (
        bool(_NYM_STATE_CONNECTED.search(text or "")),
        match.group(1).strip("[]") if match else None,
    )


def _nym_status() -> Optional[tuple[bool, Optional[str]]]:
    global _nym_last_error
    try:
        res = subprocess.run([NYM_BIN, "status"], capture_output=True, text=True, timeout=15)
    except (OSError, subprocess.TimeoutExpired) as exc:
        _nym_last_error = f"'{NYM_BIN} status' failed: {exc}"
        log.error(_nym_last_error)
        return None
    return parse_nym_status((res.stdout or "") + (res.stderr or ""))


def rotate_nym(reason: str = "Triggered", *, force: bool = False) -> bool:
    """Move the nym exit gateway; True only if the egress network changed.

    Never starts a tunnel that is off: whether nym runs is the owner's call.
    ``force`` skips the stream-lease gate only, never the rate limit.
    """
    global _nym_exit, _nym_rotations, _nym_last_attempt, _nym_last_error
    with _nym_lock:
        now = time.monotonic()
        if _nym_last_attempt is not None and now - _nym_last_attempt < NYM_MIN_INTERVAL:
            log.info("Nym rotation (%s) skipped: last attempt %.0fs ago, minimum %.0fs.",
                     reason, now - _nym_last_attempt, NYM_MIN_INTERVAL)
            return False
        leases = count_active_flow_leases()
        if not force and leases:
            log.info("Nym rotation skipped — %d active streaming flow lease(s) in progress.", leases)
            return False
        state = _nym_status()
        if state is None:
            return False
        connected, old_exit = state
        if not connected or not old_exit:
            _nym_last_error = "nym-vpn is not connected (or its exit is unreadable); not starting it"
            log.warning("Nym rotation (%s) skipped: %s.", reason, _nym_last_error)
            return False

        _nym_last_attempt = now
        log.info("Nym rotation (%s): reconnecting from exit %s.", reason, old_exit)
        try:
            res = subprocess.run([NYM_BIN, "reconnect"], capture_output=True, text=True, timeout=30)
        except (OSError, subprocess.TimeoutExpired) as exc:
            _nym_last_error = f"'{NYM_BIN} reconnect' failed: {exc}"
            log.error(_nym_last_error)
            return False
        if res.returncode != 0:
            _nym_last_error = f"'{NYM_BIN} reconnect' exited {res.returncode}: {(res.stderr or res.stdout).strip()[:200]}"
            log.error(_nym_last_error)
            return False

        deadline = time.monotonic() + NYM_RECONNECT_TIMEOUT
        new_exit: Optional[str] = None
        while time.monotonic() < deadline:
            time.sleep(2)
            state = _nym_status()
            if state and state[0] and state[1]:
                new_exit = state[1]
                if new_exit != old_exit:
                    break
        if new_exit is None:
            _nym_last_error = f"nym-vpn did not reconnect within {NYM_RECONNECT_TIMEOUT}s"
            log.error(_nym_last_error)
            return False
        if not is_distinct_egress(new_exit, old_exit):
            _nym_last_error = f"nym reconnect kept the exit network ({old_exit} -> {new_exit})"
            log.warning(_nym_last_error)
            return False

        _nym_exit = new_exit
        _nym_rotations += 1
        _nym_last_error = None
        with _nym_status_lock:
            _nym_status_cache["stamped_at"] = 0.0
        log.info("Nym rotation (%s) verified: %s -> %s.", reason, old_exit, new_exit)
        return True


# -----------------------------------------------------------------------------
# Dependency health
# -----------------------------------------------------------------------------
# /health used to answer from counters this process owned: rotations, failures,
# last success. Those describe what the rotator DID, not what it can do now. A
# rotator whose warp-svc died an hour ago still reports the last rotation and a
# clean counter, and the proxy -- which has no way to reach warp-cli itself --
# had to trust it. These checks observe the dependencies directly, and every
# one carries its own status, timestamp and detail so a reader can tell
# "healthy now" from "healthy the last time anyone looked".
#
# Every external probe is cached for its own TTL. /health is scraped by the
# proxy, by Grafana and by an operator's shell, and `warp-cli status` is a
# ~30 ms IPC call while an egress probe is a full HTTPS round trip through the
# tunnel; one slow family must not hold the other's answer hostage. Cached
# answers say how old they are rather than pretending to be live.
WARP_STATUS_TTL_SECONDS = float(os.environ.get("WARP_STATUS_TTL_SECONDS", "10"))
NYM_STATUS_TTL_SECONDS = float(os.environ.get("NYM_STATUS_TTL_SECONDS", "10"))
EGRESS_PROBE_TTL_SECONDS = float(os.environ.get("EGRESS_PROBE_TTL_SECONDS", "30"))

_warp_status_cache: Dict[str, Any] = {"stamped_at": 0.0, "data": None}
_warp_status_lock = threading.Lock()
_nym_status_cache: Dict[str, Any] = {"stamped_at": 0.0, "data": None}
_nym_status_lock = threading.Lock()
_egress_probe_cache: Dict[str, Any] = {
    "stamped_at": 0.0, "ip": None, "v6": None,
    "latency_ms": None, "error": None,
}
_egress_probe_lock = threading.Lock()
_egress_refresh_running = threading.Event()

# The last response of the rotator's own health monitor, not a summary of it.
# The monitor used to keep its counters in local variables, so /health could
# only report rotation outcomes and nothing about whether the endpoint the
# rotator exists to keep reachable was answering at all.
_health_probe_state: Dict[str, Any] = {
    "endpoint": CHECK_ENDPOINT,
    "checked_at": None,
    "ok_at": None,
    "status_code": None,
    "latency_ms": None,
    "error": None,
    "consecutive_failures": 0,
    "consecutive_server_errors": 0,
    "consecutive_transport_errors": 0,
    "total_checks": 0,
    "total_failures": 0,
}
_health_probe_lock = threading.Lock()


def _iso_now() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S%z", time.localtime())


def _quiet_run(argv: List[str], timeout: float) -> tuple[int, str, float]:
    """Run a probe command without logging.

    `_run_warp_cli` logs every invocation at INFO because it executes mutations.
    `status` is read-only and runs on every health scrape, so reusing it would
    turn a 10-second cache into 8,640 journal lines a day for no information.
    """
    started = time.monotonic()
    try:
        res = subprocess.run(argv, capture_output=True, text=True, timeout=timeout, check=False)
        out = "\n".join(p for p in (res.stdout or "", res.stderr or "") if p).strip()
        return res.returncode, out, (time.monotonic() - started) * 1000.0
    except subprocess.TimeoutExpired as exc:
        raw = b"".join(p for p in (exc.stdout, exc.stderr) if p)
        out = raw.decode("utf-8", "replace").strip() if isinstance(raw, bytes) else str(raw or "").strip()
        return 124, (out + f"\n(timed out after {timeout:g}s)").strip(), timeout * 1000.0
    except FileNotFoundError:
        return 127, f"{argv[0]} not found", 0.0
    except Exception as exc:
        return 1, f"{type(exc).__name__}: {exc}", (time.monotonic() - started) * 1000.0


def parse_warp_status(text: str) -> Dict[str, Any]:
    """Parse `warp-cli status` (text or JSON) into a tunnel state, not a bool.

    The old predicate searched for "Connected" anywhere in the output, so
    "Status update: Connecting" passed it while the handshake was still in
    flight. Requiring the state field to *start* with Connected keeps
    "Connecting" and "Disconnected" out, and keeps the network quality
    ("unstable") because a connected tunnel that drops half its packets is the
    fault this endpoint is supposed to make visible.

    The JSON form (`warp-cli -j status`) carries the quality evidence the text
    form hides, e.g. `{"status":"Connected","reason":{"NetworkDegraded":
    {"loss_percent":60.3,"rtt_ms":244}}}`. Both shapes are accepted so a CLI
    without `-j` still works.
    """
    state = None
    network = None
    loss_percent = None
    rtt_ms = None
    raw = (text or "").strip()
    if raw.startswith("{"):
        try:
            payload = json.loads(raw)
        except (TypeError, ValueError):
            payload = None
        if isinstance(payload, dict):
            state = payload.get("status")
            reason = payload.get("reason")
            if isinstance(reason, dict):
                # The first reason is the current quality verdict; its payload
                # holds the loss/RTT numbers that made the CLI call it degraded.
                for name, details in reason.items():
                    network = name
                    if isinstance(details, dict):
                        loss_percent = details.get("loss_percent")
                        rtt_ms = details.get("rtt_ms")
                    break
            elif isinstance(reason, str):
                network = reason

    if state is None:
        for line in raw.splitlines():
            stripped = line.strip()
            if not stripped:
                continue
            lowered = stripped.lower()
            if lowered.startswith("status update:"):
                state = stripped.split(":", 1)[1].strip()
            elif lowered.startswith("network:"):
                network = stripped.split(":", 1)[1].strip()
    connected = bool(state and re.match(r"^connected\b", state, re.IGNORECASE))
    return {
        "state": state or "unknown",
        "network": network,
        "connected": connected,
        "loss_percent": loss_percent,
        "rtt_ms": rtt_ms,
    }


def _warp_network_ok(network: Optional[str]) -> bool:
    """Whether a WARP quality label means "usable", across text/JSON spellings."""
    normalized = (network or "").lower().replace("_", "").replace("-", "").replace(" ", "")
    return normalized in ("", "stable", "healthy", "networkhealthy")


def warp_health(*, force: bool = False) -> Dict[str, Any]:
    """Whether the WARP CLI can actually drive a connected tunnel right now."""
    now = time.monotonic()
    if not force:
        with _warp_status_lock:
            if now - _warp_status_cache["stamped_at"] < WARP_STATUS_TTL_SECONDS:
                return dict(_warp_status_cache["data"])

    warp_bin = get_warp_bin()
    available = bool(shutil.which(warp_bin) or os.path.exists(warp_bin))
    if not available:
        data = {
            "available": False,
            "reachable": False,
            "connected": False,
            "state": "warp-cli not found",
            "network": None,
            "loss_percent": None,
            "rtt_ms": None,
            "bin": warp_bin,
            "latency_ms": None,
            "error": f"warp-cli not found (looked for {warp_bin})",
            "checked_at": _iso_now(),
        }
    else:
        # Prefer the machine-readable form: it carries the loss/RTT evidence
        # behind "Network: unstable". Fall back to text for older CLIs that do
        # not accept -j.
        rc, out, latency = _quiet_run([warp_bin, "--accept-tos", "-j", "status"], timeout=5)
        if rc != 0 or not out.lstrip().startswith("{"):
            rc, out, latency = _quiet_run([warp_bin, "--accept-tos", "status"], timeout=5)
        parsed = parse_warp_status(out)
        data = {
            "available": True,
            "reachable": rc == 0,
            "connected": parsed["connected"] if rc == 0 else False,
            "state": parsed["state"],
            "network": parsed["network"],
            "loss_percent": parsed["loss_percent"],
            "rtt_ms": parsed["rtt_ms"],
            "bin": warp_bin,
            "latency_ms": round(latency, 1),
            "error": None if rc == 0 else f"warp-cli status exited {rc}: {out[:200]}",
            "checked_at": _iso_now(),
        }
    with _warp_status_lock:
        _warp_status_cache["stamped_at"] = time.monotonic()
        _warp_status_cache["data"] = data
    return dict(data)


def _egress_probe_now() -> None:
    """Probe the address the WARP tunnel egresses from, once.

    Deliberately one HTTPS round trip and not two: get_public_ip() already
    falls back from ipify to ifconfig.me, which can cost 10 seconds when the
    tunnel is down. That is fine in the background refresher, which is where
    this normally runs, but it must never be on the /health critical path.
    """
    global _current_ip
    started = time.monotonic()
    try:
        ip = get_public_ip()
        error = None if ip else "no address returned through the configured egress"
    except Exception as exc:
        ip = None
        error = f"{type(exc).__name__}: {exc}"
    with _egress_probe_lock:
        _egress_probe_cache["stamped_at"] = time.monotonic()
        _egress_probe_cache["ip"] = ip
        _egress_probe_cache["v6"] = _current_v6
        _egress_probe_cache["latency_ms"] = round((time.monotonic() - started) * 1000.0, 1)
        _egress_probe_cache["error"] = error
    # The rotator's own pre-image was seeded once at startup and stayed None
    # for the life of the process when that first probe happened during a
    # tunnel reconnect. A successful live probe is the same observation, so it
    # fills the hole instead of leaving /status reporting "current_ip: null"
    # beside a tunnel that is plainly up.
    if ip and _current_ip is None:
        _current_ip = ip


def _refresh_egress_probe() -> None:
    """Refresh the egress cache in the background, at most one refresh at a time."""
    if _egress_refresh_running.is_set():
        return
    _egress_refresh_running.set()

    def _run():
        try:
            _egress_probe_now()
        finally:
            _egress_refresh_running.clear()

    threading.Thread(target=_run, name="egress-health-probe", daemon=True).start()


def egress_health(*, force: bool = False) -> Dict[str, Any]:
    """The tunnel's current exit address, from cache unless forced."""
    now = time.monotonic()
    with _egress_probe_lock:
        fresh = now - _egress_probe_cache["stamped_at"] < EGRESS_PROBE_TTL_SECONDS
        snapshot = dict(_egress_probe_cache)
    if force:
        _egress_probe_now()
        with _egress_probe_lock:
            snapshot = dict(_egress_probe_cache)
        fresh = True
    elif not fresh:
        # Never block /health on a dead tunnel. Return the last measured value
        # with its age and start the refresh; the next scrape gets the answer.
        _refresh_egress_probe()
    age = max(0.0, time.monotonic() - (snapshot.get("stamped_at") or 0.0))
    return {
        "ip": snapshot.get("ip"),
        "v6": snapshot.get("v6"),
        "latency_ms": snapshot.get("latency_ms"),
        "error": snapshot.get("error"),
        "stale": not fresh,
        "age_seconds": round(age, 1),
        "socks_proxy": (os.environ.get("WARP_SOCKS5_PROXY") or "").strip() or None,
    }


def nym_health(*, force: bool = False) -> Dict[str, Any]:
    """Whether NymVPN is installed, connected, and on which exit."""
    now = time.monotonic()
    if not force:
        with _nym_status_lock:
            if now - _nym_status_cache["stamped_at"] < NYM_STATUS_TTL_SECONDS:
                return dict(_nym_status_cache["data"])

    nym_bin = shutil.which(NYM_BIN) or NYM_BIN
    available = bool(shutil.which(nym_bin) or os.path.exists(nym_bin))
    if not available:
        data = {
            "available": False,
            "connected": False,
            "state": "nym-vpnc not found",
            "exit": None,
            "raw": None,
            "error": f"nym-vpnc not found (looked for {nym_bin})",
            "checked_at": _iso_now(),
        }
    else:
        rc, out, latency = _quiet_run([nym_bin, "status"], timeout=5)
        connected, exit_addr = parse_nym_status(out)
        state = next(
            (line.strip() for line in out.splitlines() if line.strip().lower().startswith("state:")),
            "unknown",
        )
        data = {
            "available": True,
            "connected": connected if rc == 0 else False,
            "state": state,
            "exit": exit_addr,
            "raw": out[:400] or None,
            "latency_ms": round(latency, 1),
            "error": None if rc == 0 else f"nym-vpnc status exited {rc}: {out[:200]}",
            "checked_at": _iso_now(),
        }
    with _nym_status_lock:
        _nym_status_cache["stamped_at"] = time.monotonic()
        _nym_status_cache["data"] = data
    return dict(data)


def health_probe_health() -> Dict[str, Any]:
    with _health_probe_lock:
        return dict(_health_probe_state)


def _note_health_probe(*, ok: bool, status_code: Optional[int] = None,
                       error: Optional[str] = None, latency_ms: Optional[float] = None,
                       server_error: bool = False, transport_error: bool = False) -> None:
    with _health_probe_lock:
        now = _iso_now()
        _health_probe_state["checked_at"] = now
        _health_probe_state["status_code"] = status_code
        _health_probe_state["latency_ms"] = round(latency_ms, 1) if latency_ms is not None else None
        _health_probe_state["error"] = error
        _health_probe_state["total_checks"] += 1
        if ok:
            _health_probe_state["ok_at"] = now
            _health_probe_state["consecutive_failures"] = 0
            _health_probe_state["consecutive_server_errors"] = 0
            _health_probe_state["consecutive_transport_errors"] = 0
        else:
            _health_probe_state["total_failures"] += 1
            _health_probe_state["consecutive_failures"] += 1
            if server_error:
                _health_probe_state["consecutive_server_errors"] += 1
            if transport_error:
                _health_probe_state["consecutive_transport_errors"] += 1


def _dependency_checks(warp: Dict[str, Any], nym: Dict[str, Any],
                       egress: Dict[str, Any], probe: Dict[str, Any]) -> Dict[str, Dict[str, Any]]:
    """One named verdict per requirement, with the evidence behind it.

    Statuses are the same vocabulary the audit tool uses (PASS/WARN/FAIL/SKIP)
    so `diagnose.py` can compare the live /health answer with its own probes
    instead of maintaining a second definition of "healthy".
    """
    checks: Dict[str, Dict[str, Any]] = {}

    if not warp.get("available"):
        checks["warp_cli"] = {"status": "FAIL", "detail": warp.get("error") or "warp-cli unavailable"}
    elif not warp.get("reachable"):
        checks["warp_cli"] = {"status": "FAIL", "detail": warp.get("error") or "warp-svc unreachable"}
    else:
        checks["warp_cli"] = {"status": "PASS", "detail": f"warp-cli reachable ({warp.get('latency_ms')}ms)"}

    if warp.get("connected"):
        detail = f"tunnel connected ({warp.get('state')}"
        if warp.get("network"):
            detail += f", network {warp['network']}"
        if warp.get("loss_percent") is not None:
            detail += f", loss {warp['loss_percent']:.1f}%"
        if warp.get("rtt_ms") is not None:
            detail += f", rtt {warp['rtt_ms']}ms"
        detail += ")"
        checks["warp_tunnel"] = {
            "status": "PASS" if _warp_network_ok(warp.get("network")) else "WARN",
            "detail": detail,
        }
    else:
        checks["warp_tunnel"] = {
            "status": "FAIL",
            "detail": f"tunnel not connected ({warp.get('state')})",
        }

    egress_ip = egress.get("ip") or egress.get("v6")
    if egress_ip and not egress.get("stale"):
        detail = f"{egress_ip} ({egress.get('age_seconds')}s old)"
        if egress.get("v6") and egress.get("ip") and egress["v6"] != egress["ip"]:
            detail += f", v6 {egress['v6']}"
        checks["warp_egress"] = {"status": "PASS", "detail": detail}
    elif egress_ip:
        # An address measured before the last refresh is evidence about then,
        # not now. Keep it visible, but do not let its age pass as current.
        checks["warp_egress"] = {
            "status": "WARN",
            "detail": f"{egress_ip} is stale ({egress.get('age_seconds')}s old); refreshing",
        }
    elif egress.get("stale"):
        checks["warp_egress"] = {"status": "WARN", "detail": "no fresh egress measurement; probe running"}
    else:
        checks["warp_egress"] = {
            "status": "FAIL",
            "detail": egress.get("error") or "no address measured through the WARP SOCKS egress",
        }

    if not nym.get("available"):
        checks["nym_tunnel"] = {"status": "SKIP", "detail": "nym-vpnc not installed"}
    elif nym.get("connected"):
        checks["nym_tunnel"] = {
            "status": "PASS",
            "detail": f"connected, exit {nym.get('exit')}",
        }
    elif nym.get("error"):
        checks["nym_tunnel"] = {"status": "WARN", "detail": nym.get("error")}
    else:
        checks["nym_tunnel"] = {"status": "SKIP", "detail": "not connected (optional layer)"}

    if _consecutive_rotation_failures >= 3:
        checks["rotation"] = {
            "status": "FAIL",
            "detail": f"{_consecutive_rotation_failures} consecutive failures; last {_last_rotation_failure}",
        }
    elif _consecutive_rotation_failures:
        checks["rotation"] = {
            "status": "WARN",
            "detail": f"{_consecutive_rotation_failures} consecutive failure(s); last success {_last_successful_rotation}",
        }
    else:
        checks["rotation"] = {
            "status": "PASS",
            "detail": f"{rotation_count} rotation(s); last success {_last_successful_rotation or 'never'}",
        }

    probe_failures = int(probe.get("consecutive_failures") or 0)
    if probe_failures >= 3:
        checks["health_probe"] = {
            "status": "FAIL",
            "detail": f"{probe_failures} consecutive failures against {probe.get('endpoint')} "
                      f"(last: {probe.get('error') or probe.get('status_code')})",
        }
    elif probe_failures:
        checks["health_probe"] = {
            "status": "WARN",
            "detail": f"{probe_failures} consecutive failure(s); last ok {probe.get('ok_at')}",
        }
    elif probe.get("checked_at"):
        checks["health_probe"] = {
            "status": "PASS",
            "detail": f"HTTP {probe.get('status_code')} in {probe.get('latency_ms')}ms at {probe.get('checked_at')}",
        }
    else:
        checks["health_probe"] = {"status": "WARN", "detail": "no health-check response recorded yet"}

    return checks


def _overall_health(checks: Dict[str, Dict[str, Any]],
                    warp: Dict[str, Any], nym: Dict[str, Any]) -> tuple[str, List[str]]:
    """Combine per-requirement verdicts into one honest status.

    WARP is the layer this service exists to move; Nym is an optional tunnel
    underneath it. When WARP cannot run but Nym is connected the rotator is
    still not doing its job, so it reports degraded rather than healthy -- but
    it is not unhealthy either, because the host still has an egress and the
    session path can still answer. That distinction is what lets the proxy's
    composite status stay useful instead of flipping everything to red the
    moment one layer is off.
    """
    reasons: List[str] = []
    has_fail = False
    has_warn = False
    for name, check in checks.items():
        status = check.get("status")
        if status == "FAIL":
            has_fail = True
            reasons.append(f"{name}: {check.get('detail')}")
        elif status == "WARN":
            has_warn = True
            reasons.append(f"{name}: {check.get('detail')}")

    if has_fail:
        # A failing WARP layer with a working Nym tunnel is a degraded
        # rotator, not a dead host. Both layers down is unhealthy.
        return ("degraded" if nym.get("connected") else "unhealthy"), reasons
    if has_warn:
        return "degraded", reasons
    if not warp.get("connected") and not nym.get("connected"):
        return "unhealthy", ["no egress tunnel is connected (WARP and Nym are both down)"]
    return "healthy", reasons


def rotation_health(*, deep: bool = False) -> Dict[str, object]:
    """Snapshot of rotation health, shared by /health and /status.

    ``consecutive_failures`` is the actionable rotation field. The dependency
    checks below answer the different question a healthcheck exists to answer:
    can this rotator change the egress RIGHT NOW, and what does the last
    response from the thing it protects actually say.
    """
    warp = warp_health(force=deep)
    nym = nym_health(force=deep)
    egress = egress_health(force=deep)
    probe = health_probe_health()
    checks = _dependency_checks(warp, nym, egress, probe)
    status, status_reasons = _overall_health(checks, warp, nym)

    return {
        "health_version": 2,
        "status": status,
        "status_reasons": status_reasons,
        "current_ip": _current_ip or egress.get("ip"),
        "rotations": rotation_count,
        "consecutive_failures": _consecutive_rotation_failures,
        "last_failure": _last_rotation_failure,
        "last_success": _last_successful_rotation,
        # Why rotation is impossible right now. Without these, /health can only
        # say "degraded" while the journal stays silent about the cause.
        "active_flow_leases": count_active_flow_leases(),
        "last_warp_error": _last_warp_error,
        "egress_v6": _current_v6,
        "nym_exit": _nym_exit or nym.get("exit"),
        "nym_rotations": _nym_rotations,
        "last_nym_error": _nym_last_error,
        # The requirements, each with its own verdict and evidence.
        "checks": checks,
        "warp": warp,
        "nym": nym,
        "egress": egress,
        "health_probe": probe,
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
    # Consecutive probes that never reached the upstream at all: DNS failure,
    # connection reset, timeout, unreachable network. Tracked apart from 5xx
    # because a 5xx proves the request arrived, while these prove it did not.
    transport_error_count = 0
    while not stop_event.is_set():
        # Same reasoning as the scheduler: this monitor dies silently if an
        # exception escapes, leaving /health green with a dead detector. The
        # outer fence covers the handlers too, since they call rotate_warp.
        try:
            started = time.monotonic()
            try:
                req = Request(endpoint, headers={"User-Agent": "WARP-Guard/1.0"}, method="HEAD")
                with urlopen(req, timeout=10) as resp:
                    latency = (time.monotonic() - started) * 1000.0
                    if resp.status == 200:
                        retry_count = 0
                        server_error_count = 0
                        transport_error_count = 0
                        _note_health_probe(ok=True, status_code=resp.status, latency_ms=latency)
                    else:
                        _note_health_probe(
                            ok=False, status_code=resp.status, latency_ms=latency,
                            error=f"HTTP {resp.status} from {endpoint}",
                        )
            except HTTPError as e:
                # The request reached the upstream, so the egress is demonstrably
                # working; only the response was unwelcome.
                transport_error_count = 0
                latency = (time.monotonic() - started) * 1000.0
                if e.code == 429:
                    _note_health_probe(
                        ok=False, status_code=e.code, latency_ms=latency,
                        error=f"HTTP 429 (rate limited) for {endpoint} ({retry_count + 1}/{max_retries})",
                    )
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
                    _note_health_probe(
                        ok=False, status_code=e.code, latency_ms=latency,
                        error=f"HTTP {e.code} from {endpoint} ({server_error_count}/{max_retries})",
                        server_error=True,
                    )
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
                    _note_health_probe(
                        ok=False, status_code=e.code, latency_ms=latency,
                        error=f"HTTP {e.code} from {endpoint}",
                    )
                    log.warning("Health check returned HTTP %d.", e.code)
            except Exception as e:
                # Everything that is not an HTTPError is a transport failure. This
                # is a *stronger* egress signal than a 5xx, and it is exactly the
                # case the rotator exists to catch. It was logged at DEBUG, so under
                # the default INFO level total egress loss produced no record, no
                # rotation, and a green /health.
                transport_error_count += 1
                _note_health_probe(
                    ok=False, latency_ms=(time.monotonic() - started) * 1000.0,
                    error=f"{type(e).__name__}: {e}",
                    transport_error=True,
                )
                log.warning(
                    "Health check could not reach %s (%d/%d): %s: %s",
                    endpoint, transport_error_count, max_retries, type(e).__name__, e,
                )
                if transport_error_count >= max_retries:
                    log.error(
                        "Health check failed to reach %s on %d consecutive attempts (%s: %s); "
                        "forcing a rotation.",
                        endpoint, transport_error_count, type(e).__name__, e,
                    )
                    transport_error_count = 0
                    rotate_warp(reason="Repeated health check transport failure")
        except Exception as exc:
            log.error("Health check iteration failed (%s); monitor continues.", exc, exc_info=True)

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

        # A lost registration leaves no SOCKS listener and nothing else repairs it,
        # least of all this loop while NymVPN keeps every rotation skipped below.
        try:
            with rotation_lock:  # a rotation removes the registration on purpose between delete and new
                _repair_warp_registration(get_warp_bin())
        except Exception:
            log.exception("WARP registration repair failed; the scheduler continues.")

        # WARP proxy mode nested inside NymVPN is ~80% lossy, so a scheduled rotation
        # fails 4x (~4.5 min) while holding the rotation lock. Rotating WARP cannot help
        # while the tunnel it rides on is the thing being rotated.
        state = _nym_status()
        if state and state[0]:
            log.info("Scheduled WARP rotation skipped: NymVPN is connected.")
            continue

        # The scheduler is the only thing that ever rotates on a timer. An
        # exception escaping this thread kills it silently: /health stays green
        # while the egress rots, and nothing can increment the failure counter
        # that would reveal it. A corrupt metrics.db, a full disk or a bug in a
        # single tick must not be able to do that, so fence every tick.
        try:
            lease_count = count_active_flow_leases()
            if lease_count != 0:
                consecutive_deferrals += 1
                pending_rotation = True
                log.info(
                    "Scheduled IP rotation deferred — %s active streaming flow lease(s) in progress. "
                    "(Deferral %d/%d)"
                    % (
                        lease_count if lease_count > 0 else "unknown number of",
                        consecutive_deferrals,
                        force_after,
                    )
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
        except Exception as exc:
            log.error(
                "Scheduled IP rotation tick failed (%s); the scheduler survives and retries next tick.",
                exc, exc_info=True,
            )

    if pending_rotation:
        log.warning("Periodic rotator stopping with a deferred IP rotation still unserviced.")

def start_rotator_http_server():
    """Serves the rotator control plane (health/status/rotate) on :8001.

    Bound to LOOPBACK only. POST /rotate has no authentication, so binding
    0.0.0.0 (the previous behaviour) let any host on the LAN or tailnet force
    an egress rotation of this machine. The sole consumer is the local proxy,
    which reads it via http://127.0.0.1:8001 (hosts/stellar/services/
    ip-rotator-proxy.nix, WARP_ROTATOR_URL), so loopback is sufficient.
    """
    try:
        from fastapi import FastAPI, HTTPException
        import uvicorn
        
        rotator_app = FastAPI()
        
        @rotator_app.get("/health")
        def http_health(deep: bool = False):
            # The composed verdict now lives in rotation_health(): status,
            # status_reasons and the per-requirement checks are computed from
            # the same observations. The old local override said "healthy"
            # whenever the rotation failure counter was zero, which stayed true
            # while warp-svc was dead and the egress probe had never succeeded.
            # `deep=true` bypasses every cache and re-probes the dependencies.
            return rotation_health(deep=deep)

        @rotator_app.post("/rotate")
        def http_rotate(layer: str = "warp"):
            # `warp` stays the default so the existing proxy caller is unchanged.
            # `nym` moves the VPN exit that the opencode session path (and WARP's
            # own underlay) egresses from; `both` does nym first, then WARP, so
            # the fresh WARP tunnel is built on the new exit.
            if layer not in ("warp", "nym", "both"):
                raise HTTPException(status_code=400, detail="layer must be warp, nym or both")
            layers: Dict[str, bool] = {}
            if layer in ("nym", "both"):
                # force: the proxy only asks once the session path is known spent, so
                # interrupting a stream costs nothing the spent exit had not already cost.
                layers["nym"] = rotate_nym(reason="Remote HTTP Trigger", force=True)
            if layer in ("warp", "both"):
                layers["warp"] = rotate_warp(reason="Remote HTTP Dashboard Trigger")
            return {
                "status": "success" if any(layers.values()) else "failed",
                "verified_ip": _current_ip,
                "nym_exit": _nym_exit,
                "layers": layers,
            }
        
        @rotator_app.get("/status")
        def http_status():
            return {**rotation_health(), "history": ip_history}

        # Loopback, not 0.0.0.0: /rotate is unauthenticated (tracker
        # my-little-flake-olql). Do not widen this without adding auth.
        uvicorn.run(rotator_app, host="127.0.0.1", port=8001, log_level="warning")
    except Exception as e:
        log.error(f"Failed to start rotator HTTP listener: {e}")

def _cleanup_warp(*, purge_registration: bool = False) -> None:
    """Drop the tunnel on shutdown without destroying the WARP identity.

    This used to run `registration delete` on every SIGTERM. The journal shows
    the service restarting repeatedly, each restart logging "WARP cleanup
    complete." and each deletion leaving warp-svc with no registration at all
    ("Skipped uploading aggregate stats because registration was none!"). A
    rotator that destroys the only credential it needs on every restart can
    never recover, so registration deletion is opt-in now.
    """
    warp_bin = get_warp_bin()
    if not shutil.which(warp_bin) and not os.path.exists(warp_bin):
        return
    log.info("Disconnecting WARP and cleaning up...")
    try:
        _run_warp_cli(warp_bin, "disconnect")
        if purge_registration:
            _run_warp_cli(warp_bin, "registration", "delete")
    except Exception as e:
        log.warning(f"Error during WARP cleanup: {e}")
    log.info("WARP cleanup complete.")


def warp_preflight() -> None:
    """Log once, at startup, whether WARP can actually be driven from here."""
    warp_bin = get_warp_bin()
    if not shutil.which(warp_bin) and not os.path.exists(warp_bin):
        log.error("warp-cli not found (looked for %s). WARP rotation is unavailable.", warp_bin)
        return
    log.info("WARP preflight: probing warp-svc via %s ...", warp_bin)
    if _warp_daemon_reachable(warp_bin):
        log.info("WARP preflight: warp-svc reachable.")
    else:
        log.error(
            "WARP preflight: warp-svc is NOT reachable from this service. Every rotation "
            "will fail until it is. Last error: %s", _last_warp_error,
        )

def main() -> None:
    elevate()
    load_proxy_list()
    global _current_ip
    _current_ip = get_public_ip()
    log.info(f"Starting IP Rotator Node... Initial Verified Public IP: {_current_ip}")
    # Seed the dependency-health cache with the startup measurement so the first
    # /health does not report a null egress beside a tunnel that just answered.
    # When the seed failed, refresh in the background rather than making the
    # first scrape pay for two HTTPS timeouts.
    if _current_ip:
        with _egress_probe_lock:
            _egress_probe_cache.update({
                "stamped_at": time.monotonic(), "ip": _current_ip,
                "v6": _current_v6, "latency_ms": None, "error": None,
            })
    else:
        _refresh_egress_probe()
    warp_preflight()

    stop_event = threading.Event()

    def _handle_signal(signum, frame):
        log.warning(f"Received signal {signum}, shutting down rotator...")
        stop_event.set()
        # Do NOT disconnect WARP on shutdown: cloudflare-warp owns the tunnel,
        # and the rotator is not its custodian. Disconnecting here leaves the
        # proxy 503ing until someone manually runs `warp-cli --accept-tos connect`.
        # See bd my-little-flake-8jfw.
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
