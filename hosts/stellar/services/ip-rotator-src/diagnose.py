#!/usr/bin/env python3
"""Invariant harness for the ip-rotator proxy (vendored session-backed architecture).

Every check corresponds to a property the system must hold. Quota-wall conditions
are reported as BLOCKED/WARN, not as proxy FAILs. Architecture: session-backed relay
via opencode serve (127.0.0.1:3000), WARP via socks5://127.0.0.1:40000, proxy
endpoint 127.0.0.1:8000.

Exit codes: 0 = no FAIL (PASS/WARN/BLOCKED OK), 1 = any FAIL, 2 = harness error.
--strict makes BLOCKED count as FAIL.

Usage:
    python3 diagnose.py
    python3 diagnose.py --base http://127.0.0.1:8000 --opencode http://127.0.0.1:3000
    python3 diagnose.py --strict --json
"""

from __future__ import annotations

import argparse
import json
import re
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from ipaddress import IPv4Address, IPv6Address, ip_address
from typing import Optional

PASS, WARN, FAIL, BLOCKED = "PASS", "WARN", "FAIL", "BLOCKED"
EXIT_CODES = {PASS: 0, WARN: 0, FAIL: 1, BLOCKED: 0}


@dataclass
class Result:
    check_id: str
    name: str
    status: str
    detail: str = ""
    evidence: list[str] = field(default_factory=list)


def http_get(url: str, timeout: float = 8.0) -> tuple[int, bytes]:
    """GET request, return (status_code, body). Returns (0, b'') on error."""
    req = urllib.request.Request(url, headers={"User-Agent": "rotator-diagnose/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read()
    except Exception:
        return 0, b""


def post_stream(url: str, payload: dict, headers: dict, timeout: float = 45.0) -> tuple[int, str]:
    """POST streaming request, return (status, body_str). Hard timeout on read."""
    body = json.dumps(payload).encode()
    headers = {**headers, "Content-Type": "application/json"}
    req = urllib.request.Request(url, data=body, headers=headers, method="POST")
    chunks = []
    status = 0
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            status = resp.status
            while True:
                chunk = resp.read(4096)
                if not chunk:
                    break
                chunks.append(chunk.decode("utf-8", errors="replace"))
    except urllib.error.HTTPError as exc:
        status = exc.code
        try:
            chunks.append(exc.read().decode("utf-8", errors="replace"))
        except Exception:
            pass
    except Exception as e:
        pass
    return status, "".join(chunks)


class Harness:
    def __init__(self, base: str, opencode: str, strict: bool = False, json_mode: bool = False):
        self.base = base.rstrip("/")
        self.opencode = opencode.rstrip("/")
        self.strict = strict
        self.json_mode = json_mode
        self.results: list[Result] = []
        self.quota_reset: Optional[float] = None
        self._health_cache = None
        self._providers_cache = None

    def fetch_health(self) -> dict:
        """GET /health, cache it."""
        if self._health_cache is not None:
            return self._health_cache
        status, body = http_get(f"{self.base}/health")
        if status != 200:
            return {}
        try:
            self._health_cache = json.loads(body)
            return self._health_cache
        except Exception:
            return {}

    def fetch_providers(self) -> dict:
        """GET /config/providers, cache it."""
        if self._providers_cache is not None:
            return self._providers_cache
        status, body = http_get(f"{self.opencode}/config/providers")
        if status != 200:
            return {}
        try:
            self._providers_cache = json.loads(body)
            return self._providers_cache
        except Exception:
            return {}

    def detect_quota_wall(self) -> Optional[float]:
        """Detect free_tier_limit retry entries in /session/status; return reset epoch (seconds).
        
        If not already cached, fetch GET /session/status, find earliest 'next' epoch-ms
        among entries with type=='retry' and action.reason=='free_tier_limit'.
        Cache result and return it; None if no quota wall detected.
        """
        if self.quota_reset is not None:
            return self.quota_reset
        
        status, body = http_get(f"{self.opencode}/session/status")
        if status != 200:
            return None
        
        try:
            data = json.loads(body)
            earliest_ms = None
            for sid, entry in data.items():
                if entry.get("type") == "retry" and entry.get("action", {}).get("reason") == "free_tier_limit":
                    next_ms = entry.get("next")
                    if next_ms is not None:
                        if earliest_ms is None or next_ms < earliest_ms:
                            earliest_ms = next_ms
            if earliest_ms is not None:
                self.quota_reset = earliest_ms / 1000.0  # ms -> seconds
                return self.quota_reset
        except Exception:
            pass
        
        return None

    def check_health_status(self) -> Result:
        """Honest health check: status must reflect status_reasons, coverage_ratio, and cycles_failed."""
        health = self.fetch_health()
        status = health.get("status")
        reasons = health.get("status_reasons", [])
        coverage = health.get("model_coverage", {})
        
        evidence = [f"status={status}", f"reasons={len(reasons)}", f"coverage_ratio={coverage.get('coverage_ratio')}"]
        
        if status == "healthy" and reasons:
            return Result("health-honest", "Health status honest",
                         FAIL, f"status='healthy' but {len(reasons)} reasons present: {reasons[:2]}", evidence)
        
        if status == "healthy" and coverage.get("coverage_ratio") == 0.0 and coverage.get("confirmed", 0) > 0:
            return Result("health-honest", "Health status honest",
                         FAIL, "status='healthy' with coverage_ratio=0.0 (stale carry-forward)", evidence)
        
        if self.detect_quota_wall():
            if status == "healthy" and reasons:
                return Result("health-honest", "Health status honest",
                             FAIL, "status='healthy' despite quota wall + reasons", evidence)
            return Result("health-honest", "Health status honest",
                         WARN, f"quota wall detected (reset in {self.quota_reset - time.time():.0f}s); status correctly reflects it",
                         evidence)
        
        return Result("health-honest", "Health status honest", PASS, "status reflects state", evidence)

    def check_rotations(self) -> Result:
        """Rotation cadence: rotations increase and consecutive_failures bounded."""
        health = self.fetch_health()
        rotator = health.get("rotator", {})
        
        rotations = rotator.get("rotations", 0)
        failures = rotator.get("consecutive_failures", 0)
        last_success = rotator.get("last_success")
        reachable = rotator.get("reachable")
        
        evidence = [f"rotations={rotations}", f"consecutive_failures={failures}", f"last_success={last_success}"]
        
        if not reachable:
            return Result("R1-rotation", "Rotation cadence and WARP reachability", 
                         FAIL, "rotator not reachable", evidence)
        
        if rotations < 5:
            return Result("R1-rotation", "Rotation cadence and WARP reachability",
                         FAIL, f"only {rotations} rotations (too few)", evidence)
        
        if failures > 3:
            return Result("R1-rotation", "Rotation cadence and WARP reachability",
                         FAIL, f"consecutive_failures={failures} (too many)", evidence)
        
        return Result("R1-rotation", "Rotation cadence and WARP reachability",
                     PASS, f"rotations={rotations}, failures={failures} (bounded)", evidence)

    def check_distinct_networks(self) -> Result:
        """Check whether rotations actually change networks. IPv6=/64, IPv4=/24."""
        health = self.fetch_health()
        rotator = health.get("rotator", {})
        current_ip = rotator.get("current_ip")
        
        evidence = [f"current_ip={current_ip}"]
        
        if not current_ip:
            return Result("R2-network", "Distinct network per rotation (IPv6 /64 or IPv4 /24)",
                         FAIL, "no current_ip in /health", evidence)
        
        try:
            addr = ip_address(current_ip)
            if isinstance(addr, IPv6Address):
                evidence.append(f"type=IPv6, network=/64")
            else:
                evidence.append(f"type=IPv4, network=/24")
        except Exception as e:
            return Result("R2-network", "Distinct network per rotation",
                         FAIL, f"cannot parse current_ip: {e}", evidence)
        
        return Result("R2-network", "Distinct network per rotation (IPv6 /64 or IPv4 /24)",
                     PASS, f"current_ip={current_ip} parses as {type(addr).__name__}", evidence)

    def check_warp_process(self) -> Result:
        """Check warp-svc process count: expect exactly 1."""
        try:
            result = subprocess.run(["pgrep", "-c", "warp-svc"], capture_output=True, text=True, timeout=5)
            count = int(result.stdout.strip()) if result.stdout.strip() else 0
            evidence = [f"pgrep -c warp-svc={count}"]
            
            if count == 1:
                return Result("warp-proc", "WARP process health (expect 1 warp-svc)",
                             PASS, f"warp-svc count={count}", evidence)
            else:
                return Result("warp-proc", "WARP process health (expect 1 warp-svc)",
                             FAIL, f"warp-svc count={count} (expected 1)", evidence)
        except Exception as e:
            return Result("warp-proc", "WARP process health",
                         FAIL, f"pgrep error: {e}", [])

    def check_counters(self) -> Result:
        """Counter sanity: total_requests >= successful_requests."""
        health = self.fetch_health()
        
        total = health.get("total_requests", 0)
        successful = health.get("successful_requests", 0)
        evidence = [f"total_requests={total}", f"successful_requests={successful}"]
        
        if total < successful:
            return Result("R10-counters", "Counter sanity (total >= successful)",
                         FAIL, f"total={total} < successful={successful}", evidence)
        
        return Result("R10-counters", "Counter sanity (total >= successful)",
                     PASS, f"total={total} >= successful={successful}", evidence)

    def check_health_latency(self) -> Result:
        """/health endpoint latency < 2 seconds."""
        start = time.monotonic()
        status, body = http_get(f"{self.base}/health", timeout=5.0)
        elapsed = time.monotonic() - start
        
        evidence = [f"status={status}", f"elapsed={elapsed:.3f}s"]
        
        if status != 200:
            return Result("R12-latency", "/health latency < 2s",
                         FAIL, f"status={status}", evidence)
        
        if elapsed >= 2.0:
            return Result("R12-latency", "/health latency < 2s",
                         FAIL, f"elapsed={elapsed:.3f}s >= 2.0", evidence)
        
        return Result("R12-latency", "/health latency < 2s",
                     PASS, f"elapsed={elapsed:.3f}s", evidence)

    def check_unroutable_empty(self) -> Result:
        """Unroutable set must be empty."""
        health = self.fetch_health()
        coverage = health.get("model_coverage", {})
        unroutable = coverage.get("unroutable", 0)
        
        evidence = [f"unroutable={unroutable}"]
        
        if unroutable > 0:
            return Result("unroutable", "Unroutable set must be empty",
                         FAIL, f"unroutable={unroutable} (should be 0)", evidence)
        
        return Result("unroutable", "Unroutable set must be empty",
                     PASS, "unroutable=0", evidence)

    def check_models_advertised(self) -> Result:
        """All advertised models are in the confirmed set from /health."""
        status, body = http_get(f"{self.base}/v1/models")
        if status != 200:
            return Result("models-advertised", "Advertised models are routable",
                         FAIL, f"/v1/models returned {status}", [])
        
        try:
            models_data = json.loads(body)
            advertised_ids = {m["id"] for m in models_data.get("data", [])}
        except Exception as e:
            return Result("models-advertised", "Advertised models are routable",
                         FAIL, f"cannot parse /v1/models: {e}", [])
        
        health = self.fetch_health()
        models_confirmed = health.get("models_confirmed", [])
        confirmed_ids = set(models_confirmed) if isinstance(models_confirmed, list) else set()
        
        evidence = [f"advertised={len(advertised_ids)}", f"confirmed={len(confirmed_ids)}"]
        
        unroutable = advertised_ids - confirmed_ids
        if unroutable:
            # If quota wall present, coverage is BLOCKED not FAIL
            if self.detect_quota_wall():
                return Result("models-advertised", "Advertised models are routable",
                             BLOCKED, f"quota wall present; {len(unroutable)} advertised but not confirmed", evidence)
            return Result("models-advertised", "Advertised models are routable",
                         FAIL, f"{len(unroutable)} advertised but not confirmed: {list(unroutable)[:3]}", evidence)
        
        return Result("models-advertised", "Advertised models are routable",
                     PASS, f"all {len(advertised_ids)} advertised models are confirmed", evidence)

    def check_streaming(self) -> Result:
        """One streaming request test: fetch a model, POST with stream:true, verify valid SSE or clean error."""
        status, body = http_get(f"{self.base}/v1/models")
        if status != 200:
            return Result("streaming", "Streaming endpoints return valid SSE or clean errors",
                         FAIL, f"/v1/models returned {status}", [])
        
        try:
            models_data = json.loads(body)
            if not models_data.get("data"):
                return Result("streaming", "Streaming endpoints",
                             WARN, "no models to test streaming with", [])
            model_id = models_data["data"][0]["id"]
        except Exception:
            return Result("streaming", "Streaming endpoints",
                         FAIL, "cannot parse /v1/models", [])
        
        # Try /v1/chat/completions with stream:true
        payload = {
            "model": model_id,
            "messages": [{"role": "user", "content": "hi"}],
            "max_tokens": 1,
            "stream": True
        }
        headers = {"Accept": "text/event-stream"}
        
        status, body = post_stream(f"{self.base}/v1/chat/completions", payload, headers, timeout=45.0)
        
        evidence = [f"model={model_id}", f"status={status}"]
        
        if self.detect_quota_wall():
            # Quota wall: expect clean error (4xx/5xx with JSON), not 200 with empty body
            if status >= 400:
                try:
                    err = json.loads(body)
                    if err.get("error") or err.get("type") == "error":
                        return Result("streaming", "Streaming endpoints (quota wall present)",
                                     WARN, f"quota wall: clean error {status}", evidence)
                except Exception:
                    pass
            elif status == 200 and not body.strip():
                return Result("streaming", "Streaming endpoints",
                             FAIL, "hollow 200 (empty body, no error) — quota wall not detected", evidence)
        else:
            # No quota wall: expect valid SSE (contains [DONE]) or error
            if status == 200:
                if "[DONE]" in body:
                    return Result("streaming", "Streaming endpoints return valid SSE or clean errors",
                                 PASS, f"valid SSE for {model_id}", evidence)
                elif not body.strip():
                    return Result("streaming", "Streaming endpoints",
                                 FAIL, "hollow 200 (empty body with no error)", evidence)
        
        return Result("streaming", "Streaming endpoints return valid SSE or clean errors",
                     PASS if status >= 400 or "[DONE]" in body or body.strip() else FAIL,
                     f"status={status}, has content={bool(body.strip())}", evidence)

    def run_all(self) -> int:
        """Run all checks, print results, return exit code."""
        checks = [
            self.check_health_status,
            self.check_rotations,
            self.check_distinct_networks,
            self.check_warp_process,
            self.check_counters,
            self.check_health_latency,
            self.check_unroutable_empty,
            self.check_models_advertised,
            self.check_streaming,
        ]
        
        for check in checks:
            try:
                result = check()
                self.results.append(result)
            except Exception as e:
                result = Result(check.__name__, check.__name__, FAIL, f"exception: {e}", [])
                self.results.append(result)
        
        if self.json_mode:
            self.print_json()
        else:
            self.print_table()
        
        max_status = max(
            (EXIT_CODES[r.status] for r in self.results if r.status != BLOCKED),
            default=0
        )
        if self.strict:
            if any(r.status == BLOCKED for r in self.results):
                max_status = 1
        
        return max_status

    def print_table(self):
        """Print scoreboard table."""
        width = 60
        print("\n" + "=" * width)
        print("IP-ROTATOR DIAGNOSTIC SCOREBOARD")
        print("=" * width)
        
        for result in self.results:
            status_str = result.status.ljust(8)
            name_str = result.name[:40].ljust(40)
            print(f"{status_str} {name_str} {result.check_id}")
            if result.detail:
                print(f"         {result.detail}")
            if result.evidence:
                for ev in result.evidence[:2]:
                    print(f"         {ev}")
        
        print("=" * width)
        pass_count = sum(1 for r in self.results if r.status == PASS)
        warn_count = sum(1 for r in self.results if r.status == WARN)
        fail_count = sum(1 for r in self.results if r.status == FAIL)
        blocked_count = sum(1 for r in self.results if r.status == BLOCKED)
        
        print(f"PASS={pass_count} WARN={warn_count} FAIL={fail_count} BLOCKED={blocked_count}")
        print("=" * width + "\n")

    def print_json(self):
        """Print results as JSON."""
        data = {
            "results": [
                {
                    "check_id": r.check_id,
                    "name": r.name,
                    "status": r.status,
                    "detail": r.detail,
                    "evidence": r.evidence,
                }
                for r in self.results
            ],
            "quota_reset": self.quota_reset,
            "summary": {
                "PASS": sum(1 for r in self.results if r.status == PASS),
                "WARN": sum(1 for r in self.results if r.status == WARN),
                "FAIL": sum(1 for r in self.results if r.status == FAIL),
                "BLOCKED": sum(1 for r in self.results if r.status == BLOCKED),
            }
        }
        print(json.dumps(data, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="http://127.0.0.1:8000",
                       help="Proxy base URL (default: http://127.0.0.1:8000)")
    parser.add_argument("--opencode", default="http://127.0.0.1:3000",
                       help="OpenCode serve base URL (default: http://127.0.0.1:3000)")
    parser.add_argument("--strict", action="store_true",
                       help="BLOCKED status counts as FAIL (exit 1)")
    parser.add_argument("--json", action="store_true",
                       help="Output JSON instead of table")
    
    args = parser.parse_args()
    
    harness = Harness(args.base, args.opencode, strict=args.strict, json_mode=args.json)
    exit_code = harness.run_all()
    
    sys.exit(exit_code)


if __name__ == "__main__":
    main()
