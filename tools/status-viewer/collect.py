#!/usr/bin/env python3
"""Status-viewer collector (Wave 1 Task 1).

Stdlib-only collector that emits a versioned JSON envelope to stdout::

    {"schema": 1, "generated_at": ..., "omo": {...}, "bd": {...},
     "sessions": {...}, "health": {...}, "errors": []}

Sources (live mode, repo-root relative):
- .omo/boulder.json ......... schema_version 2, works{} summary
- .omo/plans/*.md ........... "- [ ]/- [x]/- [~]" checkbox totals
- .omo/start-work/ledger.jsonl  tail parse (default 5 entries)
- `bd ready --json` / `bd stats --json` passthrough (trimmed)
- opencode session sqlite .... COUNT-only aggregates, never message bodies
- health .................... git status/log + rebuild-agent journal tail,
                              secret file names/mtimes only (never values)

Modes:
- default .... live collection against the enclosing repo checkout
- --snapshot . offline collection from redacted fixtures (no subprocesses
               except the python interpreter itself, no live DB reads)
- --json ..... compact single-line JSON (for piping to jq); default is
               pretty-printed JSON

Every failure degrades to an entry in ``errors[]``; the envelope is still
emitted and the exit code stays 0. Only argument-parsing failures exit 2.
"""

import argparse
import glob
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from datetime import datetime, timezone

SCHEMA = 1
EXPECTED_BOULDER_SCHEMA = 2
DEFAULT_TIMEOUT_S = 10
DEFAULT_LEDGER_TAIL = 5

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(os.path.dirname(SCRIPT_DIR))
DEFAULT_FIXTURES_DIR = os.path.join(SCRIPT_DIR, "fixtures")
LIVE_DB_PATH = os.path.expanduser(
    "~/.local/share/opencode/opencode-stable.db")

CHECKBOX_RE = re.compile(r"^\s*-\s*\[( |x|X|~)\]")

# Identity-only fields kept from `bd ready --json` items; free-text bodies
# (description, comments, etc.) are dropped to keep the envelope small.
BD_READY_FIELDS = ("id", "title", "status", "priority", "issue_type")

BD_STATS_FIELDS = ("open_issues", "ready_issues", "closed_issues",
                   "in_progress_issues", "blocked_issues", "deferred_issues",
                   "total_issues")

DONE_STATUSES = {"completed", "done", "closed"}


def utcnow_iso():
    return datetime.now(timezone.utc).isoformat()


def count_checkboxes(text):
    """Count plan checkboxes: open ``[ ]``, done ``[x]``, blocked ``[~]``."""
    counts = {"open": 0, "done": 0, "blocked": 0, "total": 0}
    for line in text.splitlines():
        match = CHECKBOX_RE.match(line)
        if not match:
            continue
        mark = match.group(1)
        if mark == " ":
            counts["open"] += 1
        elif mark in ("x", "X"):
            counts["done"] += 1
        else:
            counts["blocked"] += 1
        counts["total"] += 1
    return counts


def summarize_boulder(data):
    """Summarise boulder.json (schema_version 2, works{}) without crashing."""
    errors = []
    summary = {"schema_version": data.get("schema_version"),
               "active_work_id": data.get("active_work_id"),
               "work_count": 0,
               "works": {}}
    if data.get("schema_version") != EXPECTED_BOULDER_SCHEMA:
        errors.append("boulder: unexpected schema_version %r (expected %d)"
                      % (data.get("schema_version"), EXPECTED_BOULDER_SCHEMA))
    works = data.get("works")
    if not isinstance(works, dict):
        errors.append("boulder: missing or invalid 'works' mapping")
        return summary, errors
    for work_id, work in works.items():
        if not isinstance(work, dict):
            errors.append("boulder: work %r is not a mapping" % (work_id,))
            continue
        session_ids = work.get("session_ids") or []
        task_sessions = work.get("task_sessions") or {}
        tasks_done = sum(1 for t in task_sessions.values()
                         if isinstance(t, dict)
                         and t.get("status") in DONE_STATUSES)
        summary["works"][work_id] = {
            "status": work.get("status"),
            "active_plan": work.get("active_plan"),
            "plan_name": work.get("plan_name"),
            "session_count": len(session_ids),
            "tasks_done": tasks_done,
            "tasks_total": len(task_sessions),
        }
    summary["work_count"] = len(summary["works"])
    return summary, errors


def parse_ledger_lines(lines, tail_n=DEFAULT_LEDGER_TAIL):
    """Parse the last ``tail_n`` ledger.jsonl lines; skip malformed ones."""
    entries = []
    errors = []
    skipped = 0
    for line in lines[-tail_n:]:
        line = line.strip()
        if not line:
            continue
        try:
            entries.append(json.loads(line))
        except (json.JSONDecodeError, ValueError):
            skipped += 1
    if skipped:
        errors.append("ledger: skipped %d malformed line(s)" % skipped)
    return entries, errors


def passthrough_bd_ready(raw):
    """Trim `bd ready` items to identity fields; degrade on wrong shape."""
    if not isinstance(raw, list):
        return [], ["bd-ready: expected a JSON array, got %s"
                    % type(raw).__name__]
    items = []
    for entry in raw:
        if not isinstance(entry, dict):
            continue
        items.append({k: entry.get(k) for k in BD_READY_FIELDS
                      if k in entry})
    return items, []


def passthrough_bd_stats(raw):
    """Extract summary numbers from `bd stats`; degrade on wrong shape."""
    if not isinstance(raw, dict) or not isinstance(raw.get("summary"), dict):
        return {}, ["bd-stats: expected {summary: {...}}, got %s"
                    % type(raw).__name__]
    summary = raw["summary"]
    return {k: summary.get(k) for k in BD_STATS_FIELDS if k in summary}, []


def run_cmd(argv, timeout=DEFAULT_TIMEOUT_S):
    """Run a subprocess with a timeout; never raise, always a dict."""
    try:
        proc = subprocess.run(argv, capture_output=True, text=True,
                              timeout=timeout)
    except FileNotFoundError:
        return {"ok": False, "stdout": "", "stderr": "",
                "error": "not found: %s" % argv[0]}
    except subprocess.TimeoutExpired:
        return {"ok": False, "stdout": "", "stderr": "",
                "error": "timeout after %ds: %s" % (timeout, " ".join(argv))}
    except Exception as exc:  # noqa: BLE001 - degrade, never crash
        return {"ok": False, "stdout": "", "stderr": "",
                "error": "%s: %s" % (type(exc).__name__, exc)}
    if proc.returncode != 0:
        return {"ok": False, "stdout": proc.stdout, "stderr": proc.stderr,
                "error": "exit %d: %s" % (proc.returncode, " ".join(argv))}
    return {"ok": True, "stdout": proc.stdout, "stderr": proc.stderr,
            "error": ""}


def count_sessions(db_path):
    """COUNT-only aggregates over the session table.

    Only ``COUNT(...)`` scalars ever leave the database: no titles, no
    message bodies, no content columns are selected.
    """
    result = {"db_path": db_path, "total_sessions": 0, "by_agent": {}}
    errors = []
    try:
        con = sqlite3.connect("file:%s?mode=ro" % db_path, uri=True)
    except sqlite3.Error as exc:
        return result, ["sessions: cannot open db: %s" % exc]
    try:
        row = con.execute("SELECT COUNT(*) FROM session").fetchone()
        result["total_sessions"] = int(row[0])
        for agent, count in con.execute(
                "SELECT agent, COUNT(*) FROM session GROUP BY agent"):
            result["by_agent"][str(agent)] = int(count)
    except sqlite3.Error as exc:
        errors.append("sessions: count query failed: %s" % exc)
        result["total_sessions"] = 0
        result["by_agent"] = {}
    finally:
        con.close()
    return result, errors


def _read_text_file(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return fh.read()


def collect_omo_live(repo_root, tail_n, errors):
    """Collect boulder + plans + ledger from a live checkout."""
    omo = {"boulder": {}, "plans": {"file_count": 0, "files": {},
                                    "checkboxes": count_checkboxes("")},
           "ledger_tail": []}
    totals = count_checkboxes("")
    boulder_path = os.path.join(repo_root, ".omo", "boulder.json")
    try:
        with open(boulder_path, encoding="utf-8") as fh:
            data = json.load(fh)
        summary, errs = summarize_boulder(data)
        omo["boulder"] = summary
        errors.extend(errs)
    except FileNotFoundError:
        errors.append("omo: boulder.json not found: %s" % boulder_path)
    except (json.JSONDecodeError, ValueError) as exc:
        errors.append("omo: boulder.json parse failed: %s" % exc)
    except OSError as exc:
        errors.append("omo: boulder.json read failed: %s" % exc)

    plan_paths = sorted(glob.glob(os.path.join(repo_root, ".omo", "plans",
                                               "*.md")))
    omo["plans"]["file_count"] = len(plan_paths)
    for path in plan_paths:
        try:
            counts = count_checkboxes(_read_text_file(path))
        except OSError as exc:
            errors.append("omo: plan unreadable %s: %s"
                          % (os.path.basename(path), exc))
            continue
        omo["plans"]["files"][os.path.basename(path)] = counts
        for key in totals:
            totals[key] += counts[key]
    omo["plans"]["checkboxes"] = totals

    ledger_path = os.path.join(repo_root, ".omo", "start-work",
                               "ledger.jsonl")
    try:
        with open(ledger_path, encoding="utf-8", errors="replace") as fh:
            lines = fh.read().splitlines()
        entries, errs = parse_ledger_lines(lines, tail_n=tail_n)
        omo["ledger_tail"] = entries
        errors.extend(errs)
    except FileNotFoundError:
        errors.append("omo: ledger.jsonl not found: %s" % ledger_path)
    except OSError as exc:
        errors.append("omo: ledger.jsonl read failed: %s" % exc)
    return omo


def collect_bd_live(timeout, errors):
    """Collect `bd ready` + `bd stats` passthrough (subprocess, timeouts)."""
    bd = {"ready": [], "stats": {}}
    res = run_cmd(["bd", "ready", "--json"], timeout=timeout)
    if not res["ok"]:
        errors.append("bd-ready: %s" % res["error"])
    else:
        try:
            items, errs = passthrough_bd_ready(json.loads(res["stdout"]))
            bd["ready"] = items
            errors.extend(errs)
        except (json.JSONDecodeError, ValueError) as exc:
            errors.append("bd-ready: parse failed: %s" % exc)
    res = run_cmd(["bd", "stats", "--json"], timeout=timeout)
    if not res["ok"]:
        errors.append("bd-stats: %s" % res["error"])
    else:
        try:
            summary, errs = passthrough_bd_stats(json.loads(res["stdout"]))
            bd["stats"] = summary
            errors.extend(errs)
        except (json.JSONDecodeError, ValueError) as exc:
            errors.append("bd-stats: parse failed: %s" % exc)
    return bd


def collect_sessions_live(timeout, errors):
    """Copy the live DB to scratch, then COUNT-only aggregate on the copy."""
    _ = timeout  # copy is a local file op; subprocess timeouts do not apply
    if not os.path.exists(LIVE_DB_PATH):
        errors.append("sessions: live db not found: %s" % LIVE_DB_PATH)
        return {"db_path": LIVE_DB_PATH, "total_sessions": 0, "by_agent": {}}
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(suffix=".db",
                                         delete=False) as tmp:
            tmp_path = tmp.name
        shutil.copyfile(LIVE_DB_PATH, tmp_path)
        result, errs = count_sessions(tmp_path)
        errors.extend(errs)
        result["db_path"] = LIVE_DB_PATH
        return result
    except OSError as exc:
        errors.append("sessions: scratch copy failed: %s" % exc)
        return {"db_path": LIVE_DB_PATH, "total_sessions": 0, "by_agent": {}}
    finally:
        if tmp_path and os.path.exists(tmp_path):
            os.unlink(tmp_path)


def collect_health_live(repo_root, timeout, errors):
    """git status/log + rebuild-agent journal tail + secret file metadata."""
    health = {"git_status": "", "git_log": [], "rebuild_agent": [],
              "secrets_files": []}
    res = run_cmd(["git", "status", "--short"], timeout=timeout)
    if res["ok"]:
        health["git_status"] = res["stdout"]
    else:
        errors.append("health-git-status: %s" % res["error"])
        if res["stdout"]:
            health["git_status"] = res["stdout"]
    res = run_cmd(["git", "log", "--oneline", "-3"], timeout=timeout)
    if res["ok"]:
        health["git_log"] = res["stdout"].splitlines()
    else:
        errors.append("health-git-log: %s" % res["error"])
    res = run_cmd(["journalctl", "-u", "nixos-rebuild-agent", "--no-pager",
                   "-n", "5"], timeout=timeout)
    if res["ok"]:
        health["rebuild_agent"] = res["stdout"].splitlines()
    else:
        errors.append("health-journal: %s" % res["error"])
    # Secret metadata only: file names + mtimes/sizes. Never file contents,
    # never key values.
    for pattern in ("secrets/*/secrets.yaml",
                    "home-manager/secrets/*/secrets.yaml"):
        for path in sorted(glob.glob(os.path.join(repo_root, pattern))):
            try:
                stat = os.stat(path)
                health["secrets_files"].append({
                    "path": os.path.relpath(path, repo_root),
                    "mtime": int(stat.st_mtime),
                    "size_bytes": int(stat.st_size),
                })
            except OSError as exc:
                errors.append("health-secrets: stat failed %s: %s" % (path,
                                                                      exc))
    return health


def collect_snapshot(fixtures_dir, tail_n, errors):
    """Offline collection from redacted fixtures (no live reads)."""
    def fixture(name):
        path = os.path.join(fixtures_dir, name)
        try:
            return _read_text_file(path)
        except OSError as exc:
            errors.append("snapshot: missing fixture %s: %s" % (name, exc))
            return None

    omo = {"boulder": {}, "plans": {"file_count": 0, "files": {},
                                    "checkboxes": count_checkboxes("")},
           "ledger_tail": []}
    raw_boulder = fixture("boulder.json")
    if raw_boulder is not None:
        try:
            summary, errs = summarize_boulder(json.loads(raw_boulder))
            omo["boulder"] = summary
            errors.extend(errs)
        except (json.JSONDecodeError, ValueError) as exc:
            errors.append("snapshot: boulder.json parse failed: %s" % exc)
    raw_plan = fixture("plan-sample.md")
    if raw_plan is not None:
        counts = count_checkboxes(raw_plan)
        omo["plans"]["file_count"] = 1
        omo["plans"]["files"]["plan-sample.md"] = counts
        omo["plans"]["checkboxes"] = counts
    raw_ledger = fixture("ledger-sample.jsonl")
    if raw_ledger is not None:
        entries, errs = parse_ledger_lines(raw_ledger.splitlines(),
                                           tail_n=tail_n)
        omo["ledger_tail"] = entries
        errors.extend(errs)

    bd = {"ready": [], "stats": {}}
    raw_ready = fixture("bd-ready-sample.json")
    if raw_ready is not None:
        try:
            items, errs = passthrough_bd_ready(json.loads(raw_ready))
            bd["ready"] = items
            errors.extend(errs)
        except (json.JSONDecodeError, ValueError) as exc:
            errors.append("snapshot: bd-ready parse failed: %s" % exc)
    raw_stats = fixture("bd-stats-sample.json")
    if raw_stats is not None:
        try:
            summary, errs = passthrough_bd_stats(json.loads(raw_stats))
            bd["stats"] = summary
            errors.extend(errs)
        except (json.JSONDecodeError, ValueError) as exc:
            errors.append("snapshot: bd-stats parse failed: %s" % exc)

    sessions = {"db_path": "fixtures/sessions-sample.sql",
                "total_sessions": 0, "by_agent": {}}
    raw_sql = fixture("sessions-sample.sql")
    if raw_sql is not None:
        tmp_path = None
        try:
            with tempfile.NamedTemporaryFile(suffix=".db",
                                             delete=False) as tmp:
                tmp_path = tmp.name
            con = sqlite3.connect(tmp_path)
            try:
                con.executescript(raw_sql)
                con.commit()
            finally:
                con.close()
            sessions, errs = count_sessions(tmp_path)
            errors.extend(errs)
            sessions["db_path"] = "fixtures/sessions-sample.sql"
        except sqlite3.Error as exc:
            errors.append("snapshot: sessions fixture failed: %s" % exc)
        except OSError as exc:
            errors.append("snapshot: sessions scratch failed: %s" % exc)
        finally:
            if tmp_path and os.path.exists(tmp_path):
                os.unlink(tmp_path)

    health = {"git_status": "", "git_log": [], "rebuild_agent": [],
              "secrets_files": []}
    raw_status = fixture("git-status-sample.txt")
    if raw_status is not None:
        health["git_status"] = raw_status
    raw_log = fixture("git-log-sample.txt")
    if raw_log is not None:
        health["git_log"] = raw_log.splitlines()
    raw_journal = fixture("journal-sample.txt")
    if raw_journal is not None:
        health["rebuild_agent"] = raw_journal.splitlines()
    raw_meta = fixture("secrets-meta-sample.json")
    if raw_meta is not None:
        try:
            meta = json.loads(raw_meta)
            if isinstance(meta, list):
                health["secrets_files"] = meta
            else:
                errors.append("snapshot: secrets meta is not a list")
        except (json.JSONDecodeError, ValueError) as exc:
            errors.append("snapshot: secrets meta parse failed: %s" % exc)
    return omo, bd, sessions, health


def build_parser():
    parser = argparse.ArgumentParser(
        prog="collect.py",
        description="Status-viewer collector: emit a versioned JSON "
                    "envelope {schema, generated_at, omo, bd, sessions, "
                    "health, errors} to stdout. Stdlib only; no new "
                    "dependencies. All failures degrade to errors[], "
                    "never a crash.",
        epilog="Examples: "
               "python3 tools/status-viewer/collect.py "
               "| python3 tools/status-viewer/collect.py --snapshot "
               "| python3 tools/status-viewer/collect.py --snapshot --json "
               "| jq .omo "
               "Secret rule: file/key NAMES and mtimes only, never values.")
    parser.add_argument("--snapshot", action="store_true",
                        help="read redacted fixtures instead of live "
                             "sources (offline, deterministic)")
    parser.add_argument("--fixtures-dir", default=DEFAULT_FIXTURES_DIR,
                        help="fixtures directory for --snapshot "
                             "(default: %(default)s)")
    parser.add_argument("--json", action="store_true",
                        help="compact single-line JSON output for piping "
                             "to jq (default: pretty-printed JSON)")
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT_S,
                        help="per-subprocess timeout in seconds for bd, "
                             "git and journalctl calls (default: %(default)s)")
    parser.add_argument("--tail-n", type=int, default=DEFAULT_LEDGER_TAIL,
                        help="ledger.jsonl tail entries to include "
                             "(default: %(default)s)")
    parser.add_argument("--repo", default=REPO_ROOT,
                        help="repo root for live collection "
                             "(default: enclosing checkout %(default)s)")
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    errors = []
    if args.snapshot:
        omo, bd, sessions, health = collect_snapshot(args.fixtures_dir,
                                                     args.tail_n, errors)
    else:
        omo = collect_omo_live(args.repo, args.tail_n, errors)
        bd = collect_bd_live(args.timeout, errors)
        sessions = collect_sessions_live(args.timeout, errors)
        health = collect_health_live(args.repo, args.timeout, errors)
    envelope = {"schema": SCHEMA,
                "generated_at": utcnow_iso(),
                "omo": omo,
                "bd": bd,
                "sessions": sessions,
                "health": health,
                "errors": errors}
    if args.json:
        sys.stdout.write(json.dumps(envelope, separators=(",", ":")) + "\n")
    else:
        sys.stdout.write(json.dumps(envelope, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
