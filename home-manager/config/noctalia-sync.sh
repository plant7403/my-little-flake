#!/usr/bin/env bash
# noctalia-sync.sh — on-demand live -> repo persist routine with full drift audit.
#
# DIRECTION (live -> repo, on demand):
#   Nix stays the source of truth for every rebuild: home-manager/noctalia.nix
#   loads home-manager/config/settings.toml via builtins.fromTOML, so only what
#   is committed in the repo lands on the next switch. Edits made in the live
#   Noctalia UI diverge into ~/.local/state/noctalia/settings.toml until they
#   are pulled back with `./noctalia-sync.sh pull --yes`.
#   Persist (home-manager/persist.nix) covers BOTH .config/noctalia and
#   .local/state/noctalia, so a btrfs rollback does NOT wipe live edits —
#   drift is a config-level problem (live vs repo), not a data-loss problem.
#
# USAGE:
#   ./noctalia-sync.sh diff          # read-only: unified diff repo vs live
#   ./noctalia-sync.sh pull --yes    # backup repo file, copy live -> repo, verify
#   ./noctalia-sync.sh audit         # read-only: full drift audit (noctalia + other apps)
#   ./noctalia-sync.sh export        # force dmopp/settings-to-nix to rewrite gui-settings.nix now
#   ./noctalia-sync.sh --help        # this help
#
# NOTES:
#   - Live source is ALWAYS ~/.local/state/noctalia/settings.toml.
#     ~/.config/noctalia/config.toml is a generated/cached copy — it is shown
#     in diff output for context but NEVER pulled into the repo.
#   - diff and audit are read-only. Only `pull --yes` writes, and only after
#     backing the repo file up to settings.toml.bak-<timestamp>.
#   - gui-settings.nix (home-manager/config) is the plugin's live mirror of
#     settings.toml (minus wallpaper paths). It is a restore backup, not a
#     Nix input; `pull` triggers an export first so it is never stale.
set -euo pipefail

# Absolute repo path resolution: script dir (home-manager/config) -> repo root.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/../.." && pwd)"
REPO_SETTINGS="${REPO_ROOT}/home-manager/config/settings.toml"
LIVE_SETTINGS="${HOME}/.local/state/noctalia/settings.toml"
GENERATED_CONFIG="${HOME}/.config/noctalia/config.toml"

cmd_export() {
    noctalia msg plugin dmopp/settings-to-nix:service all export ||
        echo "WARN: export IPC failed (noctalia down or plugin not yet installed)" >&2
}

usage() {
    sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed -e 's/^# \{0,1\}//' -e '$d'
}

cmd_diff() {
    echo "=== repo -> live diff (unified) ==="
    echo "repo: ${REPO_SETTINGS}"
    echo "live: ${LIVE_SETTINGS}"
    echo
    if [[ ! -f "${LIVE_SETTINGS}" ]]; then
        echo "ERROR: live settings not found: ${LIVE_SETTINGS}" >&2
        return 1
    fi
    diff -u "${REPO_SETTINGS}" "${LIVE_SETTINGS}" || true
    echo
    echo "=== generated-file note (context only, NEVER pull this) ==="
    if [[ -f "${GENERATED_CONFIG}" ]]; then
        echo "generated: ${GENERATED_CONFIG} exists (noctalia runtime cache)."
        echo "Pull source remains ${LIVE_SETTINGS} — do not copy the generated file."
    else
        echo "generated: ${GENERATED_CONFIG} absent (nothing to note)."
    fi
}

cmd_pull() {
    cmd_export
    if [[ "${1:-}" != "--yes" ]]; then
        echo "Refusing to pull without explicit confirmation." >&2
        echo "Re-run as: ./noctalia-sync.sh pull --yes" >&2
        echo "This backs up ${REPO_SETTINGS} to settings.toml.bak-<timestamp> first." >&2
        return 2
    fi
    if [[ ! -f "${LIVE_SETTINGS}" ]]; then
        echo "ERROR: live settings not found: ${LIVE_SETTINGS}" >&2
        return 1
    fi
    local ts backup
    ts="$(date +%Y%m%d-%H%M%S)"
    backup="${REPO_SETTINGS}.bak-${ts}"
    cp -p "${REPO_SETTINGS}" "${backup}"
    echo "backup: ${backup}"
    cp -p "${LIVE_SETTINGS}" "${REPO_SETTINGS}"
    echo "pulled live -> repo."
    python3 -c "import tomllib; tomllib.load(open('${REPO_SETTINGS}','rb')); print('toml parse: OK')"
    # my-little-flake-b2ez: syntax is not schema — warn when the pull moves
    # config_version (Noctalia may have migrated the live file past the seed).
    python3 - "${backup}" "${REPO_SETTINGS}" <<'PY'
import sys, tomllib
old = tomllib.load(open(sys.argv[1], 'rb')).get('config_version')
new = tomllib.load(open(sys.argv[2], 'rb')).get('config_version')
print(f"config_version: backup={old} pulled={new}")
if old != new:
    print("WARNING: config_version changed — review the migration before committing")
PY
    # my-little-flake-b2ez: nixfmt-tree does not format bare TOML; prefer
    # taplo when available, otherwise skip (previous nix fmt path was dead).
    if command -v taplo >/dev/null 2>&1; then
        if taplo format "${REPO_SETTINGS}" 2>/dev/null; then
            echo "taplo fmt: OK"
        else
            echo "fmt: taplo failed, leaving file as pulled"
        fi
    else
        echo "fmt: skipped (taplo not on PATH; nix fmt does not handle bare TOML)"
    fi
    python3 -c "import tomllib; tomllib.load(open('${REPO_SETTINGS}','rb')); print('toml re-parse after fmt: OK')"
    echo
    echo "next steps:"
    echo "  1. git diff -- home-manager/config/settings.toml   # review what live changed"
    echo "  2. sudo /run/current-system/sw/bin/systemctl start nixos-rebuild-agent  # rebuild"
    echo "  3. git add home-manager/config/settings.toml && git commit -m \"...\"  # pathspec-only"
}

cmd_audit() {
    echo "=== (a) enabled-plugins gap: live-only IDs ==="
    python3 - "${REPO_SETTINGS}" "${LIVE_SETTINGS}" <<'PY'
import sys, tomllib
repo_path, live_path = sys.argv[1], sys.argv[2]
try:
    repo = tomllib.load(open(repo_path, 'rb'))
except FileNotFoundError:
    print(f"ERROR: repo file missing: {repo_path}"); sys.exit(1)
try:
    live = tomllib.load(open(live_path, 'rb'))
except FileNotFoundError:
    print(f"ERROR: live file missing: {live_path}"); sys.exit(1)
r = repo.get('plugins', {}).get('enabled', [])
l = live.get('plugins', {}).get('enabled', [])
print(f"repo enabled: {len(r)} | live enabled: {len(l)}")
only_live = [p for p in l if p not in r]
only_repo = [p for p in r if p not in l]
print(f"live-only ({len(only_live)}):")
for p in only_live:
    print(f"  + {p}")
print(f"repo-only ({len(only_repo)}):")
for p in only_repo:
    print(f"  - {p}")
print(f"repo config_version: {repo.get('config_version')} | live config_version: {live.get('config_version')}")
PY
    echo
    echo "=== (b) widget tables: live-only ==="
    python3 - "${REPO_SETTINGS}" "${LIVE_SETTINGS}" <<'PY'
import sys, tomllib
repo = tomllib.load(open(sys.argv[1], 'rb'))
live = tomllib.load(open(sys.argv[2], 'rb'))
rw = set((repo.get('widget', {}) or {}).keys())
lw = set((live.get('widget', {}) or {}).keys())
print(f"repo widget tables: {len(rw)} | live widget tables: {len(lw)}")
for w in sorted(lw - rw):
    print(f"  + {w}")
PY
    echo
    echo "=== (c) bar members gap ==="
    python3 - "${REPO_SETTINGS}" "${LIVE_SETTINGS}" <<'PY'
import sys, tomllib
def members(doc):
    out = set()
    try:
        bar = doc['bar']['main']
    except KeyError:
        return out
    for k in ('start', 'center', 'end'):
        out.update(bar.get(k, []) or [])
    for g in bar.get('capsule_group', []) or []:
        out.update(g.get('members', []) or [])
    return out
repo = tomllib.load(open(sys.argv[1], 'rb'))
live = tomllib.load(open(sys.argv[2], 'rb'))
rm, lm = members(repo), members(live)
print(f"repo bar members: {len(rm)} | live bar members: {len(lm)}")
for m in sorted(lm - rm):
    print(f"  + {m}")
for m in sorted(rm - lm):
    print(f"  - {m}")
PY
    echo
    echo "=== desktop_widgets count ==="
    python3 - "${REPO_SETTINGS}" "${LIVE_SETTINGS}" <<'PY'
import sys, tomllib
repo = tomllib.load(open(sys.argv[1], 'rb'))
live = tomllib.load(open(sys.argv[2], 'rb'))
print(f"repo widget_order: {len(repo.get('desktop_widgets', {}).get('widget_order', []))} | live widget_order: {len(live.get('desktop_widgets', {}).get('widget_order', []))}")
PY
    echo
    echo "=== (d) repo self-check: orphans + wiring (my-little-flake-b2ez) ==="
    python3 - "${REPO_SETTINGS}" <<'PY'
import sys, tomllib
repo = tomllib.load(open(sys.argv[1], 'rb'))
enabled = repo.get('plugins', {}).get('enabled', [])
orphans = [k for k in (repo.get('plugin_settings', {}) or {}) if k not in enabled]
print(f"plugin_settings orphans ({len(orphans)}):")
for k in sorted(orphans):
    print(f"  ! {k}")
def members(doc):
    out = set()
    try:
        bar = doc['bar']['main']
    except KeyError:
        return out
    for k in ('start', 'center', 'end'):
        out.update(bar.get(k, []) or [])
    for g in bar.get('capsule_group', []) or []:
        out.update(g.get('members', []) or [])
    return out
m = members(repo)
w = set((repo.get('widget', {}) or {}).keys())
groups = {f"group:{g.get('id')}" for g in repo.get('bar', {}).get('main', {}).get('capsule_group', []) or []}
print(f"bar members with no widget section ({len([x for x in m if x not in w and x not in groups])}):")
for x in sorted(x for x in m if x not in w and x not in groups):
    print(f"  ! {x}")
print(f"widget sections with no bar membership ({len([x for x in w if x not in m])}):")
for x in sorted(x for x in w if x not in m):
    print(f"  ? {x}")
PY
    echo
    echo "=== (e) other apps: declarative source vs live file (presence + mtime) ==="
    report_app "niri" \
        "${REPO_ROOT}/home-manager/niri.nix" \
        "${HOME}/.config/niri/config.kdl"
    report_app "zed" \
        "${REPO_ROOT}/home-manager/zed/default.nix" \
        "${HOME}/.config/zed/settings.json"
    report_app "alacritty" \
        "${REPO_ROOT}/home-manager/stellar.nix (programs.alacritty)" \
        "${HOME}/.config/alacritty/alacritty.toml"
}

report_app() {
    local name="$1" decl="$2" live="$3"
    local decl_state="missing" live_state="missing"
    # Declarative source may be a "file (section)" annotation; check the file part.
    # Resolve relative to REPO_ROOT (my-little-flake-b2ez: bare CWD-relative
    # check falsely reported "missing" when run outside the repo root).
    local decl_file="${decl%% *}"
    [[ "${decl_file}" != /* ]] && decl_file="${REPO_ROOT}/${decl_file}"
    [[ -e "${decl_file}" ]] && decl_state="present"
    if [[ -e "${live}" ]]; then
        live_state="present ($(stat -c '%y' "${live}"))"
    fi
    printf '%-9s decl: %-60s [%s]\n          live: %-60s [%s]\n' \
        "${name}" "${decl}" "${decl_state}" "${live}" "${live_state}"
}

case "${1:-}" in
    export) cmd_export ;;
    diff) cmd_diff ;;
    pull) cmd_pull "${2:-}" ;;
    audit) cmd_audit ;;
    --help | -h | help | "") usage ;;
    *)
        echo "Unknown command: $1" >&2
        usage >&2
        exit 2
        ;;
esac
