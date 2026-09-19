"""TDD tests for tools/status-viewer/collect.py (Wave 1 Task 1).

Contract under test: stdlib-only collector emitting a versioned JSON
envelope to stdout::

    {"schema": 1, "generated_at": ..., "omo": {...}, "bd": {...},
     "sessions": {...}, "health": {...}, "errors": []}

Modes: default (live sources), ``--snapshot`` (redacted fixtures under
tools/status-viewer/fixtures/), ``--json`` (compact single-line output).

Rules enforced here:
- all failures degrade to ``errors[]``, never a crash (exit 0 on degrade);
snip - session DB access is COUNT-only (never SELECT message bodies);
snip - fixtures carry no secret material (names/mtimes only, never values).
"""

import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest

STATUS_VIEWER_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if STATUS_VIEWER_DIR not in sys.path:
    sys.path.insert(0, STATUS_VIEWER_DIR)

import collect

FIXTURES_DIR = os.path.join(STATUS_VIEWER_DIR, "fixtures")


class TestCountCheckboxes(unittest.TestCase):
    def test_counts_open_done_blocked(self):
        text = (
            "- [ ] open task one\n"
            "- [x] done task\n"
            "- [X] done task upper\n"
            "- [~] blocked task\n"
            "- [ ] open task two\n"
        )
        self.assertEqual(
            collect.count_checkboxes(text),
            {"open": 2, "done": 2, "blocked": 1, "total": 5},
        )

    def test_ignores_non_checkbox_lines(self):
        text = (
            "# Plan\n"
            "- plain bullet\n"
            "- [invalid] not a checkbox\n"
            "    - [ ] indented open counts\n"
            "checkbox [x] inline is not a line checkbox\n"
        )
        result = collect.count_checkboxes(text)
        self.assertEqual(result["total"], 1)
        self.assertEqual(result["open"], 1)

    def test_empty_text(self):
        self.assertEqual(
            collect.count_checkboxes(""),
            {"open": 0, "done": 0, "blocked": 0, "total": 0},
        )


class TestSummarizeBoulder(unittest.TestCase):
    def test_schema_version_and_works_summary(self):
        data = {
            "schema_version": 2,
            "active_work_id": "demo-work",
            "works": {
                "demo-work": {
                    "status": "active",
                    "active_plan": ".omo/plans/demo.md",
                    "session_ids": ["opencode:ses_aaa", "opencode:ses_bbb"],
                    "task_sessions": {
                        "todo:1": {"status": "completed"},
                        "todo:2": {"status": "running"},
                    },
                },
                "old-work": {
                    "status": "completed",
                    "session_ids": [],
                    "task_sessions": {},
                },
            },
        }
        summary, errors = collect.summarize_boulder(data)
        self.assertEqual(errors, [])
        self.assertEqual(summary["schema_version"], 2)
        self.assertEqual(summary["active_work_id"], "demo-work")
        self.assertEqual(summary["work_count"], 2)
        demo = summary["works"]["demo-work"]
        self.assertEqual(demo["status"], "active")
        self.assertEqual(demo["session_count"], 2)
        self.assertEqual(demo["tasks_done"], 1)
        self.assertEqual(demo["tasks_total"], 2)

    def test_missing_works_degrades_to_errors(self):
        summary, errors = collect.summarize_boulder({"schema_version": 2})
        self.assertEqual(summary["works"], {})
        self.assertEqual(summary["work_count"], 0)
        self.assertTrue(any("works" in e for e in errors))

    def test_wrong_schema_version_recorded(self):
        summary, errors = collect.summarize_boulder(
            {"schema_version": 999, "works": {}}
        )
        self.assertEqual(summary["schema_version"], 999)
        self.assertTrue(any("schema_version" in e for e in errors))


class TestParseLedger(unittest.TestCase):
    def test_tail_returns_last_n_parsed(self):
        lines = [
            json.dumps({"ts": "2026-09-15T14:15:00+00:00", "event": "a"}),
            json.dumps({"ts": "2026-09-15T14:20:00+00:00", "event": "b"}),
            json.dumps({"ts": "2026-09-15T14:45:00+00:00", "event": "c"}),
        ]
        entries, errors = collect.parse_ledger_lines(lines, tail_n=2)
        self.assertEqual(errors, [])
        self.assertEqual([e["event"] for e in entries], ["b", "c"])

    def test_malformed_lines_skipped_with_error(self):
        lines = ['{"event": "ok"}', "NOT JSON {{{", '{"event": "ok2"}']
        entries, errors = collect.parse_ledger_lines(lines, tail_n=10)
        self.assertEqual([e["event"] for e in entries], ["ok", "ok2"])
        self.assertEqual(len(errors), 1)


class TestBdPassthrough(unittest.TestCase):
    def test_ready_passthrough_keeps_identity_fields(self):
        raw = [
            {"id": "proj-abc", "title": "Fix thing", "status": "open",
             "priority": 1, "issue_type": "bug", "description": "x" * 5000},
            {"id": "proj-def", "title": "Other", "status": "open",
             "priority": 2, "issue_type": "task"},
        ]
        items, errors = collect.passthrough_bd_ready(raw)
        self.assertEqual(errors, [])
        self.assertEqual(len(items), 2)
        self.assertEqual(items[0]["id"], "proj-abc")
        self.assertEqual(items[0]["title"], "Fix thing")
        # long free-text bodies are trimmed, identity fields survive
        self.assertLessEqual(len(json.dumps(items)), len(json.dumps(raw)))

    def test_stats_summary_numbers(self):
        raw = {"schema_version": 1,
               "summary": {"open_issues": 8, "ready_issues": 8,
                           "closed_issues": 132, "total_issues": 158}}
        summary, errors = collect.passthrough_bd_stats(raw)
        self.assertEqual(errors, [])
        self.assertEqual(summary["open_issues"], 8)
        self.assertEqual(summary["total_issues"], 158)

    def test_stats_wrong_shape_degrades(self):
        _, errors = collect.passthrough_bd_stats({"nope": True})
        self.assertTrue(len(errors) >= 1)


class TestSessionCounts(unittest.TestCase):
    def _make_scratch_db(self, path):
        con = sqlite3.connect(path)
        con.execute(
            "CREATE TABLE session (id TEXT PRIMARY KEY, title TEXT NOT NULL,"
            " agent TEXT, model TEXT, time_created INTEGER NOT NULL,"
            " time_updated INTEGER NOT NULL)"
        )
        con.executemany(
            "INSERT INTO session (id, title, agent, model, time_created,"
            " time_updated) VALUES (?, ?, ?, ?, ?, ?)",
            [
                ("ses_aaa", "demo one", "atlas", "model-x", 1, 2),
                ("ses_bbb", "demo two", "atlas", "model-x", 3, 4),
            ],
        )
        con.commit()
        con.close()

    def test_counts_against_scratch_copy_never_live(self):
        with tempfile.TemporaryDirectory() as tmp:
            db_path = os.path.join(tmp, "scratch.db")
            self._make_scratch_db(db_path)
            result, errors = collect.count_sessions(db_path)
            self.assertEqual(errors, [])
            self.assertEqual(result["total_sessions"], 2)
            # only aggregate scalars leave the DB: no titles/bodies
            self.assertNotIn("demo one", json.dumps(result))

    def test_missing_db_degrades_to_errors(self):
        result, errors = collect.count_sessions("/nonexistent/scratch.db")
        self.assertTrue(len(errors) >= 1)
        self.assertEqual(result["total_sessions"], 0)

    def test_count_queries_are_aggregate_only(self):
        import inspect

        source = inspect.getsource(collect.count_sessions)
        upper = source.upper()
        self.assertIn("COUNT(", upper)
        for banned in ("SELECT *", "SELECT ID", "SELECT TITLE", "SELECT BODY",
                       "MESSAGE", "CONTENT"):
            self.assertNotIn(banned, upper)


class TestRunCmd(unittest.TestCase):
    def test_timeout_degrades_without_exception(self):
        res = collect.run_cmd(["sleep", "5"], timeout=1)
        self.assertFalse(res["ok"])
        self.assertIn("timeout", res["error"].lower())

    def test_failing_command_degrades(self):
        res = collect.run_cmd(
            ["python3", "-c", "import sys; snip sys.exit(3)"], timeout=10)
        self.assertFalse(res["ok"])

    def test_missing_binary_degrades(self):
        res = collect.run_cmd(["definitely-not-a-real-binary-xyz"],
                              timeout=10)
        self.assertFalse(res["ok"])
        self.assertTrue(res["error"])


class TestSnapshotEnvelope(unittest.TestCase):
    def _run_snapshot(self):
        cmd = [sys.executable, os.path.join(STATUS_VIEWER_DIR, "collect.py"),
               "--snapshot", "--fixtures-dir", FIXTURES_DIR, "--json"]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        return proc

    def test_snapshot_emits_versioned_envelope(self):
        proc = self._run_snapshot()
        self.assertEqual(proc.returncode, 0, msg=proc.stderr[-2000:])
        env = json.loads(proc.stdout)
        for key in ("schema", "generated_at", "omo", "bd", "sessions",
                    "health", "errors"):
            self.assertIn(key, env)
        self.assertEqual(env["schema"], 1)
        self.assertIsInstance(env["errors"], list)

    def test_snapshot_matches_fixture_checkboxes(self):
        with open(os.path.join(FIXTURES_DIR, "plan-sample.md")) as fh:
            expected = collect.count_checkboxes(fh.read())
        proc = self._run_snapshot()
        env = json.loads(proc.stdout)
        self.assertEqual(env["omo"]["plans"]["checkboxes"], expected)

    def test_snapshot_carries_no_secret_values(self):
        proc = self._run_snapshot()
        body = proc.stdout
        for token in ("glsa_", "age1", "api-key"):
            self.assertNotIn(token, body)


class TestFixtureHygiene(unittest.TestCase):
    def test_fixtures_contain_no_secret_material(self):
        bad = []
        for root, _, files in os.walk(FIXTURES_DIR):
            for name in files:
                path = os.path.join(root, name)
                with open(path, errors="replace") as fh:
                    content = fh.read()
                for token in ("glsa_", "age1", "api-key"):
                    if token in content:
                        bad.append("%s: %s" % (path, token))
        self.assertEqual(bad, [])


if __name__ == "__main__":
    unittest.main()
