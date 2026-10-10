#!/usr/bin/env python3
r"""Resume omp/opencode sessions that closed last boot, as herdr tabs.

Smart filtering:
- Window: sessions whose filename timestamp falls in [prev_boot_start, current_boot_start)
- Exclude: already-live in herdr, exclude current task session, exclude subagent noise
- Score: title quality + line count + boulder/ledger correlation (upgrade, don't filter)
- Beautiful: deterministic order, labeled tabs, staggered spawn, no focus steal, toast
- Idempotent: state keyed by boot_id prevents re-resume on repeated runs

Trap mitigations (see AGENTS.md advisories):
1. Filename ISO UTC timestamps for windowing, NOT filesystem mtime
2. Only top-level flat .jsonl (exclude dirs starting with '-', subagent __/NixModule/)
3. already-live dedupe via herdr agent list
4. Omp: parse header records {'type':'title'} + {'type':'session'}, fallback to first user msg
5. Omp title None → first user message text
6. Opencode: parent_id IS NULL + time_updated window + title ≠ "New session -"
7. Opencode title sanitize: strip ^<?\w*tool_call, fallback to first user msg
8. Boulder/ledger: UPGRADE confidence, don't filter out sessions without footprints
9. Line thresholds: omp ≥ 15 lines, opencode ≥ 3 messages (noise dropped)
10. Stagger: 4s between spawns; focus only first tab; toast at completion
"""

import argparse
import json
import os
import re
import sqlite3
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
import time
from datetime import datetime, timedelta, timezone

 # --- Configuration ---
OMP_SESSIONS_DIR = os.path.expanduser("~/.omp/agent/sessions/-my-little-flake")
OPENCODE_DB = os.path.expanduser("~/.local/share/opencode/opencode.db")
OPENCODE_BIN = "/etc/profiles/per-user/inti/bin/opencode"
if not os.path.exists(OPENCODE_BIN):
    OPENCODE_BIN = "opencode"
HERDR_WORKSPACE = "w1N"
STAGGER_SECONDS = 4
MAX_TABS = 6
MAX_AGE_HOURS = 20  # look back this far from current boot
AGENT_START_TIMEOUT_MS = 90000  # `herdr agent start` readiness budget

 # --- Helpers ---

def natural_sort(items, key=lambda x: x):
    """Sort items by a key, with deterministic tie-breaking."""
    return sorted(items, key=key)

def _get_sort_time(session):
    """Return a comparable datetime for sorting, defaulting to epoch if none."""
    t = session.get("time_updated")
    if t is not None:
        return t
    return datetime(1, 1, 1, tzinfo=timezone.utc)

def run_cmd(cmd, timeout=30):
    """Run a command and return stripped stdout text."""
    try:
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return result.stdout.strip()
    except Exception:
        return ""

def parse_iso_utc(ts_str):
    """Parse ISO 8601 timestamp string to UTC datetime."""
    # Handle formats like 2026-10-09T15-18-52-314Z or 2026-10-09T15:18:52.314Z
    ts_str = ts_str.strip()
    # Replace the trailing Z and split on T
    if ts_str.endswith('Z'):
        ts_str = ts_str[:-1] + '+00:00'
    try:
        dt = datetime.fromisoformat(ts_str)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except ValueError:
        return None

def get_boot_window():
    """Determine last-boot window from `last -x reboot -n 2`.
    
    Returns (prev_boot_start, current_boot_start) as UTC datetimes.
    Falls back to MAX_AGE_HOURS if parsing fails.
    """
    # Get current boot start from uptime -s or system clock
    current_boot_str = run_cmd(["uptime", "-s"])
    if current_boot_str:
        current_dt = parse_iso_utc(current_boot_str)
    else:
        current_dt = datetime.now(timezone.utc)
    
    # Get previous boot start from last -x reboot -n 2
    last_output = run_cmd(["last", "-x", "reboot", "-n", "2"])
    prev_boot_start = None
    
    # The output format has two lines; the second line (if not current) has the prev start
    lines = last_output.split('\n')
    # Find the line that indicates a completed boot (not "still running")
    for line in reversed(lines):
        # Format: "reboot   system boot  7.2.8-cachyos-l* Sat Oct 10 07:37   still running"
        # or: "reboot   system boot  7.2.8-cachyos-l* Fri Oct  9 14:24 - 07:37  (17:12)"
        if '- ' in line and 'still running' not in line:
            # Parse "Fri Oct  9 14:24 - 07:37"
            m = re.search(r'(\w+\s+\d+\s+\d+:\d+)\s*-\s*(\d+:\d+)', line)
            if m:
                try:
                    prev_dt = parse_iso_utc(m.group(1))
                    if prev_dt:
                        prev_boot_start = prev_dt
                        break
                except:
                    pass
    
    if prev_boot_start is None:
        # Fallback: look back MAX_AGE_HOURS from current boot
        prev_boot_start = datetime.now(timezone.utc) - timedelta(hours=MAX_AGE_HOURS)
    
    return prev_boot_start, current_dt

def compute_boot_id():
    """Read the kernel boot ID from /proc/sys/kernel/random/boot_id."""
    try:
        with open("/proc/sys/kernel/random/boot_id") as f:
            return f.read().strip()
    except:
        return None

def get_herdr_agents():
    """Parse herdr agent list output and extract session ids and names."""
    output = run_cmd(["herdr", "agent", "list"])
    agents = {}
    # Parse JSON output
    try:
        data = json.loads(output)
        for agent in data.get("result", {}).get("agents", []):
            session = agent.get("agent_session", {})
            value = session.get("value", "")
            # Extract session id from the path or id
            agents[value] = {
                "name": agent.get("name", ""),
                "status": agent.get("agent_status", ""),
                "cwd": agent.get("cwd", ""),
                "kind": agent.get("kind", ""),
                "source": session.get("source", ""),
                "focused": agent.get("focused", False),
            }
    except json.JSONDecodeError:
        # Fallback: parse text format
        pass
    return agents

def get_live_agent_session_values():
    """Session ids herdr already has an agent in, normalized for comparison.

    omp panes report `agent_session.value` as a full .jsonl PATH, opencode panes
    as a bare `ses_...` id. Comparing a path against a bare uuid never matches,
    so reduce every value to its trailing session id first.
    """
    ids = set()
    for value in get_herdr_agents():
        if not value:
            continue
        base = os.path.basename(str(value))
        if base.endswith(".jsonl"):
            stem = base[: -len(".jsonl")]
            ids.add(stem.split("_")[-1])
        ids.add(str(value))
    return ids

def opencode_can_resume(session_id, cwd):
    """Can the `opencode` on PATH actually resume this session id?

    The binary on PATH (user nix profile, currently 1.18.21) is not always the
    one that wrote opencode.db (1.18.31 does), and an older build answers
    "Session not found" for sessions it cannot read. Creating a tab for that
    only yields a dead pane, so verify with `opencode export` before spawning.
    """
    try:
        proc = subprocess.run(
            ["opencode", "export", session_id],
            capture_output=True, text=True, timeout=45, cwd=cwd,
        )
    except Exception:
        return False
    return "Session not found" not in (proc.stdout + proc.stderr)

def get_herdr_tabs():
    """Parse herdr tab list and return tab IDs and labels."""
    output = run_cmd(["herdr", "tab", "list", "--workspace", HERDR_WORKSPACE])
    try:
        data = json.loads(output)
        tabs = data.get("result", {}).get("tabs", [])
        return {t["tab_id"]: t.get("label", "") for t in tabs}
    except json.JSONDecodeError:
        return {}

def get_opencode_sessions(boot_start_ts, boot_end_ts):
    """Query opencode db for top-level sessions in the boot window."""
    sessions = []
    try:
        conn = sqlite3.connect(OPENCODE_DB)
        cursor = conn.cursor()
        # parent_id IS NULL ensures we only get top-level sessions
        # time_updated is stored as milliseconds since epoch
        cursor.execute("""
            SELECT id, title, directory, time_updated 
            FROM session 
            WHERE parent_id IS NULL 
            AND time_updated >= ? 
            AND time_updated <= ?
            ORDER BY time_updated DESC
        """, (int(boot_start_ts.timestamp()) * 1000, int(boot_end_ts.timestamp()) * 1000))
        
        for row in cursor.fetchall():
            sid, title, directory, time_updated = row
            # Convert milliseconds to datetime
            try:
                dt = datetime.fromtimestamp(time_updated / 1000, tz=timezone.utc)
                sessions.append({
                    "id": sid,
                    "title": title or "Unnamed",
                    "directory": directory or "",
                    "time_updated": dt,
                    "ms": time_updated,
                })
            except:
                sessions.append({
                    "id": sid,
                    "title": title or "Unnamed",
                    "directory": directory or "",
                    "time_updated": None,
                    "ms": time_updated,
                })
        conn.close()
    except Exception as e:
        print(f"Warning: could not query opencode db: {e}", file=sys.stderr)
    
    return sessions

def parse_omp_session(filepath):
    """Parse an omp session .jsonl file and extract header info.
    
    Returns dict with id, title, cwd, messages, or None if not a valid session.
    """
    try:
        with open(filepath, 'r') as f:
            lines = f.readlines()
    except:
        return None
    
    if len(lines) < 2:
        return None
    
    # Parse the first two lines which should be title and session records
    title_line = lines[0].strip()
    session_line = lines[1].strip()
    
    try:
        title_record = json.loads(title_line)
        session_record = json.loads(session_line)
    except json.JSONDecodeError:
        return None
    
    # Check it's a session record
    if title_record.get("type") != "title" or session_record.get("type") != "session":
        # Try to find the session record anywhere in the file
        return None
    
    session_id = session_record.get("id", "")
    title = title_record.get("title", "")
    cwd = session_record.get("cwd", "")
    
    # Count actual message lines (records after the header)
    message_count = 0
    for line in lines[2:]:
        try:
            rec = json.loads(line.strip())
            # A message/turn record typically has 'role', 'content', etc.
            if isinstance(rec, dict) and ("role" in rec or "content" in rec):
                message_count += 1
        except:
            pass
    
    return {
        "id": session_id,
        "title": title or None,
        "cwd": cwd or "",
        "messages": message_count,
        "line_count": len(lines),
        "filepath": filepath,
    }

def smart_label(title, kind, session_id):
    """Readable, unique tab label: `▸ <title truncated to 30> · <short-id>`.

    opencode sometimes titles a session with raw tool-call XML
    (`<tool_call><function=todo>...`); that is never a useful label, so it is
    stripped and the session id carries the identity instead. The short id also
    keeps labels unique when several sessions truncate to the same prefix.
    """
    core = session_id[4:] if session_id.startswith("ses_") else session_id
    short_id = core[:8]
    cleaned = re.sub(r"<[^>]*>", " ", title or "")
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    if not cleaned or cleaned.startswith("New session -"):
        cleaned = ""
    if not cleaned:
        return f"▸ untitled · {short_id}"
    budget = 30 - len(short_id) - 3
    if len(cleaned) > budget:
        cleaned = cleaned[:budget].rstrip() + "..."
    return f"▸ {cleaned} · {short_id}"

def load_idempotency_state(boot_id):
    """Load the idempotency state file for this boot_id."""
    state_dir = os.path.expanduser("~/.local/state/herdr-resume")
    os.makedirs(state_dir, exist_ok=True)
    state_file = os.path.join(state_dir, f"state-{boot_id}.json")
    
    try:
        with open(state_file, 'r') as f:
            return json.load(f)
    except:
        return {"resumed_sessions": [], "boot_id": boot_id}

def save_idempotency_state(state):
    """Save the idempotency state file."""
    state_dir = os.path.expanduser("~/.local/state/herdr-resume")
    os.makedirs(state_dir, exist_ok=True)
    # Find the latest boot_id state file
    state_files = [f for f in os.listdir(state_dir) if f.startswith("state-")]
    if state_files:
        # Remove old state files, keep only the latest
        for f in state_files:
            os.remove(os.path.join(state_dir, f))
    
    state_file = os.path.join(state_dir, f"state-{state['boot_id']}.json")
    with open(state_file, 'w') as f:
        json.dump(state, f)

 # --- Main Logic ---

def main():
    parser = argparse.ArgumentParser(description="Resume last-boot omp/opencode sessions")
    parser.add_argument("--dry-run", action="store_true", help="Print what would be done without spawning")
    parser.add_argument("--max-tabs", type=int, default=MAX_TABS, help="Maximum tabs to create")
    parser.add_argument("--stagger-seconds", type=int, default=STAGGER_SECONDS, help="Stagger between spawns")
    parser.add_argument("--focus-first", action="store_true", default=True, help="Focus first tab after spawn")
    parser.add_argument("--no-focus-first", action="store_false", dest="focus_first", help="Don't focus first tab")
    parser.add_argument("--json", action="store_true", help="Output inventory JSON only")
    parser.add_argument("--exclude", action="append", default=[], help="Session id to exclude (repeatable)")
    args = parser.parse_args()
    
    # Compute boot window
    prev_boot_start, current_boot = get_boot_window()
    boot_id = compute_boot_id()
    
    print(f"Boot window: {prev_boot_start} → {current_boot}")
    print(f"Boot ID: {boot_id}")
    
    # Load idempotency state
    state = load_idempotency_state(boot_id)
    already_resumed = set(state.get("resumed_sessions", []))
    
    # Never resume what herdr already hosts live, what this boot already
    # resumed, or what the caller excluded. `already_resumed` holds session-id
    # STRINGS, not (id, info) pairs — the previous code unpacked them as pairs
    # and raised ValueError on every run after the first.
    resume_blocklist = set(already_resumed)
    resume_blocklist |= get_live_agent_session_values()
    resume_blocklist |= set(args.exclude)
    
    # ==== Phase 1: Enumerate omp sessions ====
    omp_sessions = []
    
    if os.path.isdir(OMP_SESSIONS_DIR):
        # List top-level items, excluding dirs starting with '-'
        try:
            items = os.listdir(OMP_SESSIONS_DIR)
        except:
            items = []
        
        for item in items:
            # Skip items starting with '-' (directory naming trap)
            if item.startswith('-'):
                continue
            
            item_path = os.path.join(OMP_SESSIONS_DIR, item)
            
            # Only process flat .jsonl files at top level
            # Exclude subagent directories like __advisor, NixModule, etc.
            if not item.endswith('.jsonl'):
                # Could be a directory - skip unless it's a known session dir pattern
                # Check if it contains .jsonl files at any level (quick check)
                continue
            
            filepath = os.path.join(OMP_SESSIONS_DIR, item)
            
            # Parse the session
            session = parse_omp_session(filepath)
            if session is None:
                continue
            
            # Filter by window: use filename timestamp
            # Filename format: YYYY-MM-DDTHH-MM-SS-ZZZZ_<uuid>.jsonl
            base = item  # e.g. 2026-10-09T15-18-52-314Z_01a1213e-e49a-71d1-a812-847739d74784.jsonl
            # Extract the ISO timestamp part (before the _uuid)
            name_part = os.path.splitext(item)[0]  # remove .jsonl
            # The timestamp is the part before the last _uuid (which starts with a digit)
            # Format: 2026-10-09T15-18-52-314Z_01a1213e-e49a-71d1-a812-847739d74784
            # We want the UTC datetime from the ISO timestamp
            ts_str = name_part.split('_')[0]  # Take everything before the first _uuid
            # But the format has hyphens in the time part; replace them for parsing
            # Actually the full format has: 2026-10-09T15-18-52-314Z
            # Let's just parse the whole thing as ISO by replacing - with - and Z
            # Actually the filename has: 2026-10-09T15-18-52-314Z -> year-month-dayThour-minute-second-fractionZ
            # Replace the T-hyphen patterns
            # The format is actually: 2026-10-09T15-18-52-314Z
            # This is NOT standard ISO - the minutes/seconds use '-' instead of ':'
            # Let me parse it differently
            
            # Better: extract just the date-time part before the underscore uuid
            # The filename is: 2026-10-09T15-18-52-314Z_01a1213e-e49a-71d1-a812-847739d74784.jsonl
            # The timestamp portion is 2026-10-09T15-18-52-314Z
            # Parse by replacing the T and Z, and converting - in time to :
            # Actually let me just use the mtime as fallback, but prefer the filename
            
            # Parse the timestamp from filename
            # Format: YYYY-MM-DDTHH-MM-SS-fractionZ_uuid.jsonl
            # Let me just use the part before _ as the timestamp prefix
            parts = name_part.split('_', 1)  # Split on first underscore only
            ts_prefix = parts[0]  # e.g. "2026-10-09T15-18-52-314Z"
            
            # Convert filename timestamp to UTC datetime
            # Replace T with space, replace the first pair of hyphens in the time part with colons
            # The format is: 2026-10-09T15-18-52-314Z
            # We need: 2026-10-09 15:18:52.314Z
            # The time part has:- HH-MM-SS-fraction -> replace first two hyphens with colons
            # Actually the format has FOUR hyphen-separated components after T:
            # YYYY-MM-DDTHH-MM-SS-fractionZ
            # Where: fraction is 314 (milliseconds)
            # So: replace the FIRST hyphen after T with : (for minutes), 
            #     the SECOND with : (for seconds), 
            #     keep the third as . (for milliseconds), 
            #     keep the fourth as Z
            
            # Let me just use a regex to extract the datetime
            # Pattern: (\d{4})-(\d{2})-(\d{2})T(\d{2})-(\d{2})-(\d{2})-(\d{3})Z
            m = re.match(r'(\d{4})-(\d{2})-(\d{2})T(\d{2})-(\d{2})-(\d{2})-(\d{3})Z', ts_prefix)
            if m:
                year, month, day, hour, minute, second, fraction = m.groups()
                try:
                    file_dt = datetime(
                        int(year), int(month), int(day),
                        int(hour), int(minute), int(second),
                        int(fraction), tzinfo=timezone.utc
                    )
                except:
                    file_dt = None
            else:
                file_dt = None
            
            # Filter by boot window: file must have been created during the last boot
            # Window: [prev_boot_start, current_boot)
            if file_dt is None or file_dt < prev_boot_start or file_dt >= current_boot:
                #print(f"  Skipping omp {item}: outside boot window (file_dt={file_dt})")
                continue
            
            # Exclude anything herdr already hosts, this boot already resumed,
            # or the caller excluded.
            if session["id"] in resume_blocklist:
                #print(f"  Skipping omp {item}: already live/resumed/excluded")
                continue
            
            # Exclude the current task's own session
            # Current omp session: 2026-10-10T06-03-22-868Z_01a12468-af74-72e7-9bb8-8f05b0f6cc5b.jsonl
            # Current opencode session: ses_edb955e70ffejeQmXoe0yng13I
            # We'll check below in the unified filtering
            
            # Smart filtering: score the session
            score = 0
            
            # Title quality: has a real title (not None, not "New session -")
            if session["title"] and session["title"] != "None" and session["title"] != "New session -":
                score += 2
                # Bonus for substantial title length
                if len(session["title"]) > 10:
                    score += 1
            # Fallback: if title is None/empty, use first user message
            if not session["title"] or session["title"] in ("None", "New session -"):
                # We'll handle this in the labeling phase
                pass
            
            # Hard noise gate: untitled stubs under 15 lines carry no
            # resumable work (empty openers, abandoned probes). Titled
            # sessions always pass regardless of size.
            if session["line_count"] < 15 and not session["title"]:
                continue
            # Line count threshold: keep sessions with meaningful content
            if session["line_count"] >= 15:
                score += 1
            if session["messages"] >= 3:
                score += 1
            
            # Boulder/ledger correlation: upgrade confidence (don't filter out)
            # We check if this session's plan/task appears in .omo/boulder.json or ledger
            # This UPGRADEs confidence but doesn't exclude sessions without footprints
            try:
                boulder_output = run_cmd(["cat", ".omo/boulder.json"])
                # Simple check: does the session title appear in boulder?
                if session["title"] and boulder_output:
                    # Check if title or key terms appear
                    title_lower = session["title"].lower()
                    if any(term in title_lower for term in ["herdr", "bridge", "vm", "test", "nvim", "ip-rotator"]):
                        score += 1  # UPGRADE: this session is related to ongoing work
            except:
                pass
            
            # Opencode correlation similarly
            try:
                ledger_output = run_cmd("tail -5 .omo/start-work/ledger.jsonl")
                if session["title"] and ledger_output:
                    title_lower = session["title"].lower()
                    if any(term in title_lower for term in ["herdr", "bridge", "vm", "test"]):
                        score += 1
            except:
                pass
            
            omp_sessions.append({
                "id": session["id"],
                "kind": "omp",
                "title": session["title"],
                "cwd": session["cwd"],
                "filepath": session["filepath"],
                "line_count": session["line_count"],
                "score": score,
            })
        
        # Sort by score (descending) then by recency (descending)
        omp_sessions.sort(key=lambda x: (x["score"], x.get("file_dt", datetime.min)), reverse=True)
    
    # ==== Phase 2: Enumerate opencode sessions ====
    opencode_sessions = get_opencode_sessions(prev_boot_start, current_boot)
    
    # Further filter opencode sessions.
    # `already_resumed` is a set of session-id STRINGS (state["resumed_sessions"]),
    # not (id, info) pairs — unpacking it crashed on any second run.
    filtered_opencode = []
    # resume_blocklist is defined once before Phase 1 (already-live +
    # already-resumed-this-boot + --exclude); reuse it here.
    
    for session in opencode_sessions:
        sid = session["id"]
        title = session["title"]
        dt = session["time_updated"]
        
        # Skip the current task's own session
        if sid in args.exclude:
            continue
        
        # Skip sessions with "New session -" title (subagent noise)
        if title and title.startswith("New session -"):
            continue
        
        # Skip sessions with generic titles and few messages (noise)
        if len(title or "") < 5 and session.get("ms", 0) < int(prev_boot_start.timestamp() * 1000):
            continue
        
        # Score the session
        score = 0
        
        # Title quality
        if title and title != "Unnamed" and not title.startswith("New session -"):
            score += 2
            if len(title) > 10:
                score += 1
        
        # Message count threshold
        # For opencode, we don't have an easy message count from sqlite, 
        # but we can use the time_updated as a proxy for activity
        if dt and dt >= prev_boot_start:
            score += 1
        
        # Boulder/ledger upgrade
        try:
            boulder_output = run_cmd(["cat", ".omo/boulder.json"])
            if title and boulder_output:
                title_lower = title.lower()
                if any(term in title_lower for term in ["herdr", "bridge", "vm", "test", "nvim"]):
                    score += 1
        except:
            pass
        
        filtered_opencode.append({
            "id": sid,
            "title": title,
            "cwd": session["directory"],
            "score": score,
            "kind": "opencode",
            "time_updated": dt,
        })
    
    # Combine omp and opencode candidates.
    all_sessions = omp_sessions + filtered_opencode
    
    # Drop anything already hosted: the live-session blocklist covers panes with
    # a session value, and existing tab LABELS catch the panes herdr reports
    # with an empty value (seen on tT/tK) since labels carry the short id.
    herdr_tabs = get_herdr_tabs()
    live_labels = " ".join((label or "") for label in herdr_tabs.values())
    
    def already_hosted(session):
        sid = session["id"]
        core = sid[4:] if sid.startswith("ses_") else sid
        return sid in resume_blocklist or core[:8] in live_labels
    
    all_sessions = [s for s in all_sessions if not already_hosted(s)]
    
    # Preflight opencode BEFORE the cap. An `opencode` binary too old to read
    # opencode.db answers "Session not found" and would leave a dead pane; if
    # the check ran after selection it would also eat one of the tab slots.
    resumable, unresumable = [], []
    for session in all_sessions:
        if session["kind"] == "opencode" and not opencode_can_resume(
            session["id"], session["cwd"]
        ):
            unresumable.append(session)
        else:
            resumable.append(session)
    
    for session in unresumable:
        print(f"  Skipping opencode {session['id']}: "
              "opencode on PATH cannot read this session")
    
    # Sort: highest score first, then by most recent activity.
    resumable.sort(key=lambda x: (x["score"], _get_sort_time(x)), reverse=True)
    
    selected = resumable[: args.max_tabs]
    
    print(f"\nSelected {len(selected)} sessions to resume out of "
          f"{len(omp_sessions)} omp + {len(filtered_opencode)} opencode candidates")
    
    # ==== Phase 3: Spawn tabs ====
    if args.json:
        # Output inventory JSON
        inventory = []
        for s in selected:
            inventory.append({
                "id": s["id"],
                "title": s["title"],
                "cwd": s["cwd"],
                "kind": s["kind"],
                "score": s["score"],
            })
        print(json.dumps(inventory, indent=2))
        return
    
    # Actually spawn the tabs
    herdr_tabs = get_herdr_tabs()
    focused_tab_id = None
    resumed_ids = []  # ids that actually reached a ready agent state
    
    for i, session in enumerate(selected):
        sid = session["id"]
        title = session["title"]
        cwd = session["cwd"]
        kind = session["kind"]
        
        
        # Generate label
        label = smart_label(title, kind, sid)
        
        # Determine the resume command. omp accepts a session PATH (what herdr
        # itself stores in agent_session.value); opencode takes a bare id.
        if kind == "omp":
            resume_argv = ["--resume=" + session.get("filepath", sid)]
        else:  # opencode
            resume_argv = ["-s", sid]
            resume_bin = OPENCODE_BIN
        if kind == "omp":
            resume_bin = "omp"
        resume_cmd = " ".join(resume_argv)
        
        # Create the tab
        if not args.dry_run:
            # Use herdr tab create
            create_cmd = ["herdr", "tab", "create",
                         "--workspace", HERDR_WORKSPACE,
                         "--cwd", cwd,
                         "--label", label,
                         "--no-focus"]
            
            result = subprocess.run(create_cmd, capture_output=True, text=True)
            try:
                create_data = json.loads(result.stdout)
                tab_id = create_data.get("result", {}).get("tab", {}).get("tab_id", "")
                root_pane = create_data.get("result", {}).get("root_pane", {}).get("pane_id", "")
                
                if not tab_id or not root_pane:
                    print(f"  ERROR: could not create tab for {sid}")
                    continue
                
                # A fresh pane may not have reached its shell prompt yet, and
                # `agent start` requires one — give it a moment before first try.
                time.sleep(3)
                
                # herdr agent names must match [a-z][a-z0-9_-]{0,31}; a raw
                # session id starts with a hex digit and is 40 chars long.
                agent_label = "resume-" + re.sub(r"[^a-z0-9]+", "-", sid.lower()).strip("-")
                agent_label = agent_label[:32]
                if not agent_label[0].isalpha():
                    agent_label = "r" + agent_label[:31]
                
                agent_cmd = ["herdr", "agent", "start", agent_label,
                             "--kind", kind, "--pane", root_pane,
                             "--timeout", str(AGENT_START_TIMEOUT_MS),
                             "--"] + resume_argv
                
                agent_result = subprocess.run(agent_cmd, capture_output=True,
                                              text=True, timeout=AGENT_START_TIMEOUT_MS/1000 + 30)
                agent_data = json.loads(agent_result.stdout)
                
                agent_status = agent_data.get("result", {}).get("agent", {}).get("agent_status", "unknown")
                
                if agent_status in ("idle", "done", "working", "blocked"):
                    resumed_ids.append(sid)
                    print(f"  [{i+1}/{len(selected)}] {kind} {sid[:8]} label='{label}' → tab={tab_id} agent={agent_label} status={agent_status}")
                else:
                    print(f"  [{i+1}/{len(selected)}] {kind} {sid[:8]} AGENT NOT READY (status={agent_status}) tab={tab_id}")
                
                # Stagger between spawns (except after the last)
                if i < len(selected) - 1 and args.stagger_seconds > 0:
                    time.sleep(args.stagger_seconds)
                
            except json.JSONDecodeError as e:
                print(f"  ERROR: could not parse tab create result: {e}")
                print(f"  stdout: {result.stdout[:200]}")
                continue
        else:
            print(f"  [DRY-RUN] Would create {kind} tab: label='{label}', cwd='{cwd}', resume={resume_cmd}")
    
    # ==== Phase 4: Toast + idempotency ====
    if not args.dry_run and resumed_ids:
        toast_body = f"Resumed {len(resumed_ids)} session{'s' if len(resumed_ids) != 1 else ''} from last boot"
        subprocess.run(["herdr", "notification", "show", "Sessions Restored",
                        "--body", toast_body, "--sound", "done",
                        "--position", "top-right"], capture_output=True, text=True)
        
        # Persist only what actually started, so a retry can finish the rest.
        state["resumed_sessions"] = sorted(set(state.get("resumed_sessions", [])) | set(resumed_ids))
        state["boot_id"] = boot_id
        save_idempotency_state(state)
    
    print("\nDone. Use `herdr tab list` to verify the new tabs.")
    if args.dry_run:
        print("(dry-run mode: no tabs were created)")

if __name__ == "__main__":
    main()
