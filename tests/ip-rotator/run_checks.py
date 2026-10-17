#!/usr/bin/env python3
"""End-to-end checks for the ip-rotator fork against a scripted upstream.

Runs the REAL proxy (hosts/stellar/services/ip-rotator-src) in front of the
scriptable fake, then asserts what each scripted upstream status did to
/v1/models and /health. No live Zen, no WARP, no quota: every verdict the
proxy can reach is produced by a row in the scenario file.

Usage:
    python3 run_checks.py <scenario.json>

Exit 0 = all assertions held. Exit 1 = at least one failed (they are all
printed; the run is not abandoned at the first failure, because the whole
point is to see the classification of every status side by side).
"""

import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
FORK = os.environ.get(
    "IP_ROTATOR_SRC",
    os.path.abspath(os.path.join(HERE, "..", "..", "hosts", "stellar", "services", "ip-rotator-src")),
)


def free_port() -> int:
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def wait_for_http(url: str, timeout: float):
    deadline = time.time() + timeout
    last = None
    while time.time() < deadline:
        try:
            with urllib.request.urlopen(url, timeout=3) as resp:
                return json.loads(resp.read().decode())
        except Exception as exc:  # noqa: BLE001 - any failure is "not up yet"
            last = exc
            time.sleep(1)
    raise RuntimeError(f"{url} never came up: {last}")


class Checks:
    def __init__(self):
        self.results = []

    def check(self, name: str, ok: bool, detail: str = ""):
        self.results.append((name, bool(ok), detail))
        mark = "PASS" if ok else "FAIL"
        print(f"[{mark}] {name}" + (f" -- {detail}" if detail else ""), flush=True)

    @property
    def failed(self):
        return [r for r in self.results if not r[1]]


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    scenario_path = sys.argv[1]
    with open(scenario_path) as fh:
        scenario = json.load(fh)

    fake_port = free_port()
    proxy_port = free_port()
    workdir = tempfile.mkdtemp(prefix="iprot-check-")
    fake = proxy = None

    try:
        fake_env = dict(os.environ)
        fake_env["FAKE_UPSTREAM_CONFIG"] = scenario_path
        fake_env["FAKE_UPSTREAM_PORT"] = str(fake_port)
        fake = subprocess.Popen(
            [sys.executable, os.path.join(HERE, "fake_upstream.py")],
            env=fake_env, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT,
            start_new_session=True,
        )
        wait_for_http(f"http://127.0.0.1:{fake_port}/provider", 30)

        proxy_env = dict(os.environ)
        proxy_env.update({
            "METRICS_DB_PATH": os.path.join(workdir, "metrics.db"),
            "PROXY_LIST_FILE": os.path.join(workdir, "proxies.txt"),
            "OPENCODE_ZEN_HOST": "127.0.0.1",
            "OPENCODE_ZEN_PORT": str(proxy_port),
            "OPENCODE_ZEN_TARGET_BASE": f"http://127.0.0.1:{fake_port}/zen/v1",
            "OPENCODE_SESSION_BASE": f"http://127.0.0.1:{fake_port}",
            "SESSION_UPSTREAM_ENABLED": "1",
            # No CUSTOM_OUTBOUND_PROXY and no WARP: the direct probe then goes
            # straight at the fake, which is the topology under test.
            "WARP_ROTATOR_URL": f"http://127.0.0.1:{free_port()}",
            "MODEL_DISCOVERY_INTERVAL": "20",
            "MODEL_PROBE_TTL_SECONDS": "30",
            "MODEL_PROBE_RETRY_SECONDS": "15",
            "PYTHONPATH": FORK,
        })
        proxy = subprocess.Popen(
            [sys.executable, os.path.join(FORK, "server.py")],
            env=proxy_env, cwd=FORK, stdout=open(os.path.join(workdir, "proxy.log"), "w"),
            stderr=subprocess.STDOUT, start_new_session=True,
        )

        base = f"http://127.0.0.1:{proxy_port}"
        wait_for_http(f"{base}/health", 60)

        # Let discovery finish a cycle (or two, for verdict retries).
        deadline = time.time() + scenario.get("settle_seconds", 120)
        while time.time() < deadline:
            health = wait_for_http(f"{base}/health", 10)
            if health.get("model_coverage", {}).get("probe_cycles", 0) >= scenario.get("min_cycles", 2):
                break
            time.sleep(3)

        health = wait_for_http(f"{base}/health", 10)
        models = wait_for_http(f"{base}/v1/models", 10)
        advertised = sorted(m["id"] for m in models["data"])
        coverage = health.get("model_coverage", {})

        checks = Checks()
        print("\n--- observed ---")
        print("advertised :", advertised)
        print("refused    :", health.get("models_refused_reasons"))
        print("unprobed   :", health.get("models_unprobed_reasons"))
        print("unroutable :", sorted(health.get("models_unroutable") or []))
        print("status     :", health.get("status"))
        print()

        for model_id, expectation in scenario.get("expect", {}).items():
            kind = expectation["verdict"]
            if kind == "advertised":
                checks.check(f"{model_id}: advertised", model_id in advertised,
                             f"advertised={advertised}")
            elif kind == "refused":
                checks.check(f"{model_id}: refused", model_id not in advertised,
                             f"advertised={advertised}")
            elif kind == "absent_from_catalog":
                checks.check(
                    f"{model_id}: never probed (absent from zen catalog)",
                    model_id in (health.get("models_unroutable") or [])
                    or model_id not in advertised,
                    f"unroutable={sorted(health.get('models_unroutable') or [])}",
                )
            reason = expectation.get("reason_contains")
            if reason:
                blob = json.dumps({
                    "refused": health.get("models_refused_reasons"),
                    "unprobed": health.get("models_unprobed_reasons"),
                })
                checks.check(f"{model_id}: reason mentions {reason!r}", reason in blob,
                             f"blob={blob[:300]}")

        if scenario.get("expect_status"):
            checks.check(f"status == {scenario['expect_status']}",
                         health.get("status") == scenario["expect_status"],
                         f"status={health.get('status')}")

        # Phase 2: pull the shared link out from under the proxy and assert the
        # fault is reported as a LINK fault. This is the trap that costs an hour:
        # a dead WARP tunnel 503s every model, which reads exactly like N dead
        # models and sends you editing the catalogue. Nothing may be recorded as
        # a model refusal while the link itself is down.
        link = scenario.get("link_down")
        if link:
            print("\n--- phase 2: shared link down ---", flush=True)
            before = set(advertised)
            try:
                req = urllib.request.Request(
                    f"http://127.0.0.1:{fake_port}/_control/link_down",
                    data=json.dumps({"on": True}).encode(),
                    headers={"content-type": "application/json"},
                )
                urllib.request.urlopen(req, timeout=5).read()
            except Exception as exc:  # noqa: BLE001
                checks.check("control: link down", False, f"{type(exc).__name__}: {exc}")

            cycles_before = health.get("model_coverage", {}).get("probe_cycles", 0)
            deadline = time.time() + link.get("settle_seconds", 120)
            while time.time() < deadline:
                time.sleep(5)
                probe = wait_for_http(f"{base}/health", 10)
                if probe.get("model_coverage", {}).get("probe_cycles", 0) > cycles_before:
                    health = probe
                    break
            after = sorted(m["id"] for m in wait_for_http(f"{base}/v1/models", 10)["data"])
            refused = health.get("models_refused_reasons") or {}
            unprobed = health.get("models_unprobed_reasons") or {}

            print("advertised_after :", after)
            print("refused_after    :", refused)
            print("unprobed_after   :", unprobed)
            print("status_after     :", health.get("status"), flush=True)

            if link.get("expect_refused_empty", True):
                checks.check(
                    "link down: no model recorded as refused",
                    not refused,
                    f"refused={refused}",
                )
            if link.get("expect_inconclusive_only", True):
                verdicts = set(list(refused.values()) + list(unprobed.values()))
                bad = {v for v in verdicts
                       if not (v.startswith("session:unavailable")
                               or v.startswith("session:unanswered")
                               or v.startswith("session:expired")
                               or v.startswith("direct:unavailable")
                               or v.startswith("direct:unanswered"))}
                checks.check(
                    "link down: every negative verdict is inconclusive/link-shaped",
                    not bad,
                    f"unexpected={sorted(bad)}",
                )
            if link.get("expect_advertised_retained"):
                checks.check(
                    "link down: previously working models stay advertised",
                    before.issubset(set(after)),
                    f"before={sorted(before)} after={after}",
                )


        print(f"\n{len(checks.results) - len(checks.failed)}/{len(checks.results)} checks passed")
        if checks.failed:
            print("\nFAILED:")
            for name, _, detail in checks.failed:
                print(f"  - {name} ({detail})")
            print("\n--- proxy log tail ---")
            try:
                with open(os.path.join(workdir, "proxy.log")) as fh:
                    print("".join(fh.readlines()[-60:]))
            except OSError:
                pass
            return 1
        return 0
    finally:
        for proc in (proxy, fake):
            if proc and proc.poll() is None:
                try:
                    os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
                except OSError:
                    pass
        shutil.rmtree(workdir, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
