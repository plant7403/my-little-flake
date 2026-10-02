# Builder-host → stellar VictoriaLogs (runbook, owner host-hands)

Ship logs from the Ubuntu builder box (`c2r19s1`, user `egkuznet`, kernel 5.15,
Docker 28.1.1) into VictoriaLogs on **stellar**, Tailscale only. Useful container
output is entrypoint stdout activity: `[builder] working: load=… procs=… jobs: …`,
`[builder] tunnel session opened/closed`, `[rotator]` WARP/proxy/rotator + `WARNING`
lines. Stellar keeps 14d at 40% memory cap (`grafana-logs.nix`) — nothing to rotate.

**Tailnet only, by design.** `9428` is deliberately absent from `allowedTCPPorts` in
`hosts/stellar/configuration.nix`; it is reachable because `modules/nixos/tailscale.nix`
sets `trustedInterfaces = [ "tailscale0" ]` + `checkReversePath = "loose"`, exempting
tailscale0 from the allowlist. Never add a public `openPort` to fix a failure — fix
tailnet reachability. No tokens/keys: the insert API is unauthenticated inside the
tailnet. **Execution:** host SSH is policy-denied for users, so every step runs *on the
box* via the existing host-hands channel (dropbox watcher as `egkuznet`); root or
physical steps are tagged `[HOST-HANDS]` / `[HOST-HANDS][SUDO]`.

## A. Install the shipper (no root needed)

**A1. Preflight — tailnet reach to stellar**

```sh
tailscale ping -c 2 stellar          # or: ping -c 2 100.64.0.12
curl -s -o /dev/null -w '%{http_code}\n' http://100.64.0.12:9428/health
```
Expected: `pong from stellar (100.64.0.12) …` then `200`. `no matching peer` means
off-tailnet or not headscale-approved — fix that first, nothing below works.

**A2. Group membership for `docker logs` / journal**

```sh
id -nG | tr ' ' '\n' | grep -xE 'docker|adm' || echo MISSING
```
Expect at least `docker`. Missing → `[HOST-HANDS][SUDO] usermod -aG docker egkuznet`
(and `-aG adm egkuznet` if `journalctl` returns nothing), then re-login in a new shell.
Not fatal otherwise: the shipper ships the journal alone when `docker logs` fails.

**A3. Shipper script** (tailnet URL only; no secret material)

```sh
mkdir -p ~/vl-ship
cat > ~/vl-ship/vl_ship.py <<'PY'
#!/usr/bin/env python3
"""Ship host journal + builder containers to stellar VictoriaLogs (jsonline)."""
import json, os, subprocess as sp, time, urllib.request as u
URL = "http://100.64.0.12:9428/insert/jsonline?_stream_fields=host&host=builder-host"
CURS = os.path.expanduser("~/vl-ship/cursor")
iso = lambda t: time.strftime("%Y-%m-%dT%H:%M:%SZ", t)
run = lambda c: (lambda p: p.stdout if p.returncode == 0 else "")(sp.run(c, capture_output=True, text=True))
jl = lambda f: json.dumps({**{"host": "builder-host"}, **f})
while True:
    end = time.time()
    start = float(open(CURS).read().strip()) if os.path.exists(CURS) else end - 300
    out = []
    for r in run(["journalctl", "-o", "json", "--no-pager", "--since", iso(start), "--until", iso(end)]).splitlines():
        try: j = json.loads(r)
        except ValueError: continue
        us = j.get("__REALTIME_TIMESTAMP")
        out.append(jl({"_time": iso(int(us) / 1e6) if us else iso(end),
                       "_msg": j.get("MESSAGE", ""), "_unit": j.get("_SYSTEMD_UNIT", "journal")}))
    for c in ("nix-builder", "opencode-rotator"):
        for r in run(["docker", "logs", "--timestamps", c, "--since", iso(start), "--until", iso(end)]).splitlines():
            ts, _, m = r.partition(" ")          # --timestamps prefixes 'ts msg'
            out.append(jl({"_time": ts or iso(end), "_msg": m, "_container": c}))
    open(CURS, "w").write(str(end))
    b = "\n".join(out).encode()
    if b:
        try:
            with u.urlopen(u.Request(URL, data=b, headers={"Content-Type": "application/stream"}), timeout=30) as r:
                if r.status != 204: print("VL", r.status, r.read()[:120], flush=True)
        except Exception as e: print("ship-failed", e, flush=True)
    time.sleep(15)
PY
chmod 700 ~/vl-ship/vl_ship.py
```
Expected: no output; `ls -l ~/vl-ship/vl_ship.py` → `-rwx------`. First run ships only
the last 5 minutes (no backlog flood), then follows a cursor file forward.

**A4. User unit + boot persistence**

```sh
mkdir -p ~/.config/systemd/user
printf '[Unit]\nDescription=Ship builder-host logs to stellar VictoriaLogs\nAfter=network-online.target\n\n[Service]\nType=simple\nExecStart=%%h/vl-ship/vl_ship.py\nRestart=always\nRestartSec=5\n\n[Install]\nWantedBy=default.target\n' > ~/.config/systemd/user/vl-ship.service
systemctl --user daemon-reload
loginctl enable-linger egkuznet || echo 'NEED SUDO: loginctl enable-linger'
```
Expected: no output (`%%h` is the home specifier, escaped for printf). No
`docker.service` reference is needed — `After=` is ordering-only, no pull-in. Without
linger the shipper runs only while `egkuznet` is logged in; `NEED SUDO` →
`[HOST-HANDS][SUDO] loginctl enable-linger egkuznet`.

**A5. Start**

```sh
systemctl --user enable --now vl-ship.service
sleep 20
systemctl --user is-active vl-ship.service       # expect: active
journalctl --user -u vl-ship -n 10 --no-pager   # expect: empty (no ship-failed)
```

## B. Verify

**B1. Insert self-test from the builder host** — expect `204`

```sh
curl -s -o /dev/null -w '%{http_code}\n' -H 'Content-Type: application/stream' \
  --data-binary $'{"_time":"2026-09-30T00:00:00Z","_msg":"vl-ship selftest"}\n' \
  'http://100.64.0.12:9428/insert/jsonline?_stream_fields=host&host=builder-host'
```

**B2. Windows the shipper reads** — expect non-zero counts (0 is real only if the
container genuinely printed nothing)

```sh
for c in nix-builder opencode-rotator; do printf '%s %s\n' "$c" "$(docker logs -t --since 5m "$c" | wc -l)"; done
journalctl --since 5m | wc -l
```

**B3. End-to-end from stellar** — expect JSON lines with `"host":"builder-host"`; the
second query must return `[builder] working: load=…` / `tunnel session` lines

```sh
curl -sG http://100.64.0.12:9428/select/logsql/query \
  --data-urlencode 'query=host:builder-host' --data-urlencode 'limit=10' --data-urlencode 'start=10m'
curl -sG http://100.64.0.12:9428/select/logsql/query \
  --data-urlencode 'query=host:builder-host AND _container:nix-builder' \
  --data-urlencode 'limit=5' --data-urlencode 'start=10m'
```

## C. Rollback

```sh
systemctl --user disable --now vl-ship.service
systemctl --user daemon-reload
rm -f ~/.config/systemd/user/vl-ship.service ~/vl-ship/vl_ship.py ~/vl-ship/cursor
```
Expected: `Removed …vl-ship.service`, `is-active` → `inactive`. Boot-persistence revert:
`[HOST-HANDS][SUDO] loginctl disable-linger egkuznet`. Ingested rows age out under the
14d retention; nothing outside `~/vl-ship` + the user unit is touched.

## D. Optional: systemd-journal-upload, journal only `[HOST-HANDS][SUDO]`

Cannot read `docker logs`, and uses VL's journald-native endpoint with `Fields=` (not
`_stream_fields=`) — keep A3 for the containers, or drop its `journalctl` loop, to avoid
double-ingesting the host journal.

```sh
mkdir -p /etc/systemd/journal-upload.conf.d
printf '[Upload]\nURL=http://100.64.0.12:9428/insert/journald\nFields=host=builder-host\n' > /etc/systemd/journal-upload.conf.d/builder.conf
systemctl enable --now systemd-journal-upload
```
Expected: `systemctl is-active systemd-journal-upload` → `active`.