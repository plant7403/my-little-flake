#!/usr/bin/env bash
# herdr-agent-pane.sh — spawn an agent session inside a herdr pane.
# Usage: scripts/herdr-agent-pane.sh [agent] [cwd]
#   agent  default: omp
#   cwd    default: /home/inti/my-little-flake
#
# WHY: herdr tracks an agent only when the agent runs in a pane herdr spawned. An agent
# started from any other terminal is invisible to `herdr agent list` and to the herdr TUI.
# This makes visibility structural instead of migrating live sessions.
#
# Learned 2026-10-03: the pane_id from `herdr pane split` is at .result.pane.pane_id, NOT
# .result.pane_id. Herdr sandboxes panes into a private mount namespace, so probe files
# written by a pane never appear in the host /tmp — verify pane actions via `herdr pane read`,
# not by checking for a marker file. `herdr pane run` DOES execute (including compound
# commands); it does not merely stage text.
set -u

HERDR="${HERDR:-/run/current-system/sw/bin/herdr}"
AGENT="${1:-omp}"
CWD="${2:-/home/inti/my-little-flake}"

[ -x "$HERDR" ] || { echo "herdr not found at $HERDR" >&2; exit 127; }
"$HERDR" session list >/dev/null 2>&1 || { echo "herdr server not running" >&2; exit 1; }

jqf() { python3 -c "import json,sys; $1" 2>/dev/null; }

# Split from an existing agent pane when one exists (keeps the agent grouping tidy);
# otherwise split the focused pane.
parent="$("$HERDR" pane list 2>/dev/null | jqf '
d=json.load(sys.stdin)["result"]["panes"]
a=[p["pane_id"] for p in d if p.get("agent")]
f=[p["pane_id"] for p in d if p.get("focused")]
print((a or f or [d[0]["pane_id"]])[0])')"
[ -n "${parent:-}" ] || { echo "no pane to split from" >&2; exit 1; }

new="$("$HERDR" pane split --pane "$parent" --direction right --cwd "$CWD" 2>/dev/null | jqf '
print(json.load(sys.stdin)["result"]["pane"]["pane_id"])')"
[ -n "${new:-}" ] || { echo "split failed (parent=$parent)" >&2; exit 1; }

"$HERDR" pane rename "$new" "$AGENT" >/dev/null 2>&1
"$HERDR" pane run "$new" "$AGENT" >/dev/null 2>&1

# Poll rather than sleep a fixed amount: omp needs ~8s to boot, and herdr adopts the
# agent after the spawn. Measured 2026-10-03 — a fixed 3s wait always reported "no agent".
state=""
for _ in $(seq 1 10); do
  sleep 3
  state="$("$HERDR" pane get "$new" 2>/dev/null | jqf '
r=json.load(sys.stdin)["result"]["pane"]
print(r.get("agent") or "none", r.get("agent_status") or "unknown")')"
  case "${state:-}" in
    none*) ;;
    *) break ;;
  esac
done
echo "pane=$new parent=$parent agent=$AGENT cwd=$CWD"
echo "herdr sees: ${state:-unreadable}"
case "${state:-}" in
  none*) echo "WARN: pane has no agent yet — check '$HERDR pane read $new'" >&2 ;;
esac