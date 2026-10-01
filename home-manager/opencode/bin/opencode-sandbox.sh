#!/usr/bin/env bash
#
# opencode-sandbox.sh — bwrap sandbox wrapper for `opencode` (create-only wave).
#
# What it does:
#   (1) bind-masks secret paths so they are never visible inside the sandbox,
#   (2) mirrors XDG opencode dirs into an ephemeral temp dir (--no-sandbox-style runs),
#   (3) execs `opencode "$@"`.
#
# Path note: baseline CREATE list (2026-09-21) proposed opencode/sandbox.sh;
# this wave ships bin/opencode-sandbox.sh per task spec.
#
# Wiring notes (read before adding HM config — this wave ships the file only):
#   N1. bwrap availability: baseline 2026-09-21 confirms bwrap is NOT on PATH
#       (/run/current-system/sw/bin/bwrap absent). The sandbox backend must be
#       provided via nixpkgs `pkgs.bubblewrap` when the HM module wiring lands.
#       Until then this script degrades cleanly: a `command -v bwrap` check
#       prints a hint and falls back to --print-only (dry-run) instead of
#       failing obscurely.
#   N2. nix-dba patterns honoured (lemma mcb0d1cd6d370): secrets-dir tmpfs
#       shadowing, --unshare-all + --die-with-parent, install_ro dual-mode
#       (read-only install/store binds vs read-write work dirs), temp-XDG
#       mirror for --no-sandbox-style runs.
#   N3. HM exec-bit: symlinks via xdg.configFile/home.file may drop +x. When
#       wiring, set `executable = true` on the configFile entry. The worktree
#       +x bit is recorded in git (chmod +x before `git add`); HM must still
#       declare it — git exec-bits do not survive store symlinks.
#   N4. Persist context: persist.nix covers ~/.config/opencode (+ share/state/
#       cache). The temp mirror here is ephemeral BY DESIGN (removed after the
#       run) for dry-run / --no-sandbox runs; it never replaces persisted state.
#   N5. Secret-text ban: this script NEVER cats/echos secret content. Dry-run
#       output shows paths + present|absent + counts only. `opencode "$@"`
#       args are NOT expanded in --print-only (argv may carry tokens); only
#       the arg COUNT is shown.
#
# Usage:
#   opencode-sandbox.sh [--print-only] [--no-sandbox] [--] [opencode args...]
#
# Exit codes: 0 dry-run/help/successful run,
#             1 secret-mask refusal (--no-sandbox with worktree *.key present),
#             2 bad flags / unusable environment.
set -euo pipefail

PROG="${0##*/}"

print_help() {
  cat <<'HELP'
Usage: opencode-sandbox.sh [--print-only] [--no-sandbox] [--] [opencode args...]

Sandbox wrapper around `opencode` (bubblewrap backend).

  --print-only   Dry-run: print secret masks (DENY), the bwrap argv preview and
                 the temp-XDG exports. Executes nothing, creates nothing.
  --no-sandbox   No bwrap: mirror XDG opencode dirs into a temp dir, export
                 XDG_*_HOME at it, then run opencode directly. Refuses (DENY,
                 exit 1) if worktree *.key material is found — without bwrap
                 there is nothing to mask it with.
  --help, -h     Show this help and exit.

Secret masking (bwrap mode):
  DENY dir   ~/.config/sops            -> --tmpfs shadow
  DENY dir   /run/secrets              -> --tmpfs shadow
  DENY file  $SOPS_AGE_KEY_FILE, else ~/.config/sops/age/keys.txt
                                           -> --bind-try /dev/null
  DENY files ./*.key + ./.git/git-crypt/keys/* (count only, names withheld)
                                           -> per-file --bind /dev/null at exec

Sandbox flags honour nix-dba: --unshare-all + --die-with-parent; install_ro
dual-mode (--ro-bind /nix/store + system profile, --bind work dirs rw).

Needs `bwrap` on PATH (nixpkgs: pkgs.bubblewrap). If missing, bwrap mode
degrades to --print-only with a hint (clean fallback, still exit 0).
HELP
}

# --- flag parsing -----------------------------------------------------------
MODE="exec"
while [[ $# -gt 0 ]]; do
  case "${1:-}" in
    --help | -h)
      print_help
      exit 0
      ;;
    --print-only)
      MODE="print"
      shift
      ;;
    --no-sandbox)
      MODE="nosandbox"
      shift
      ;;
    --)
      shift
      break
      ;;
    --*)
      echo "$PROG: unknown flag: $1" >&2
      print_help >&2
      exit 2
      ;;
    *)
      break
      ;;
  esac
done
ARGC="$#"

# --- environment guards ------------------------------------------------------
HOME_DIR="${HOME:-}"
if [[ -z "$HOME_DIR" ]]; then
  echo "$PROG: HOME is unset; refusing to run" >&2
  exit 2
fi

# --- secret inventory (paths + presence only, never content) -----------------
SOPS_DIR="$HOME_DIR/.config/sops"
RUN_SECRETS="/run/secrets"
KEYS_FILE="${SOPS_AGE_KEY_FILE:-$SOPS_DIR/age/keys.txt}"

present() {
  if [[ -e "$1" ]]; then
    printf 'present'
  else
    printf 'absent'
  fi
}

# Worktree git-crypt *.key scan: count only, filenames NEVER printed
# (heuristic scope: top-level + git-crypt key dir; documented, see --help).
KEY_COUNT=0
shopt -s nullglob
_key_hits=(./*.key ./.git/git-crypt/keys/*)
shopt -u nullglob
KEY_COUNT="${#_key_hits[@]}"

# --- temp XDG base ------------------------------------------------------------
# Print mode is side-effect free: preview path only, nothing created.
# Exec modes create BASE lazily via make_base() AFTER the deny/bwrap gates,
# so refused or degraded runs leave no temp dirs behind.
if [[ "$MODE" == "print" ]]; then
  # shellcheck disable=SC2004 (arithmetic $$ pid expansion is intended)
  BASE="/tmp/opencode-sandbox-$$-preview"
  BASE_NOTE="preview path; created only in exec modes"
  XDG_CONFIG="$BASE/config"
  XDG_SHARE="$BASE/share"
  XDG_STATE="$BASE/state"
  XDG_CACHE="$BASE/cache"
else
  BASE=""
  BASE_NOTE="ephemeral; removed after the run"
  XDG_CONFIG=""
  XDG_SHARE=""
  XDG_STATE=""
  XDG_CACHE=""
fi

make_base() {
  BASE="$(mktemp -d "${TMPDIR:-/tmp}/opencode-sandbox-XXXXXX")"
  XDG_CONFIG="$BASE/config"
  XDG_SHARE="$BASE/share"
  XDG_STATE="$BASE/state"
  XDG_CACHE="$BASE/cache"
}

cleanup_base() {
  if [[ "$MODE" != "print" && -n "${BASE:-}" && -d "$BASE" ]]; then
    rm -rf "$BASE"
  fi
}

# Seed list: copy current opencode XDG content into the temp mirror so the
# sandbox runs configured (config present, secrets absent — only the four
# opencode dirs are ever copied).
seed_mirror() {
  mkdir -p "$XDG_CONFIG" "$XDG_SHARE" "$XDG_STATE" "$XDG_CACHE"
  if [[ -d "$HOME_DIR/.config/opencode" ]]; then
    cp -a "$HOME_DIR/.config/opencode" "$XDG_CONFIG/opencode"
  fi
  if [[ -d "$HOME_DIR/.local/share/opencode" ]]; then
    cp -a "$HOME_DIR/.local/share/opencode" "$XDG_SHARE/opencode"
  fi
  if [[ -d "$HOME_DIR/.local/state/opencode" ]]; then
    cp -a "$HOME_DIR/.local/state/opencode" "$XDG_STATE/opencode"
  fi
  if [[ -d "$HOME_DIR/.cache/opencode" ]]; then
    cp -a "$HOME_DIR/.cache/opencode" "$XDG_CACHE/opencode"
  fi
}

# --- dry-run rendering ---------------------------------------------------------
print_dry_run() {
  local bwrap_state="$1"
  {
    echo "# $PROG --print-only (dry-run; nothing executed, nothing created)"
    echo "# bwrap: $bwrap_state"
    echo "# workdir: $PWD"
    echo ""
    echo "## SECRET MASKS (DENY — never bound into the sandbox)"
    echo "DENY dir  $SOPS_DIR ($(present "$SOPS_DIR")) -> --tmpfs shadow"
    echo "DENY dir  $RUN_SECRETS ($(present "$RUN_SECRETS")) -> --tmpfs shadow"
    echo "DENY file $KEYS_FILE ($(present "$KEYS_FILE")) -> --bind-try /dev/null"
    echo "DENY worktree *.key under workdir: $KEY_COUNT file(s) (count only, names withheld) -> per-file --bind /dev/null at exec"
    echo ""
    echo "## BWRAP ARGV PREVIEW (--unshare-all + --die-with-parent per nix-dba)"
    echo "bwrap \\"
    echo "  --unshare-all --die-with-parent \\"
    echo "  --proc /proc --dev /dev \\"
    echo "  --ro-bind /nix/store /nix/store \\"
    echo "  --ro-bind-try /run/current-system /run/current-system \\"
    echo "  --ro-bind-try /etc/resolv.conf /etc/resolv.conf \\"
    echo "  --ro-bind-try /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt \\"
    echo "  --ro-bind-try /etc/passwd /etc/passwd \\"
    echo "  --bind \"$HOME_DIR\" \"$HOME_DIR\" \\"
    echo "  --bind-try \"$PWD\" \"$PWD\" --chdir \"$PWD\" \\"
    echo "  --tmpfs \"$SOPS_DIR\" \\"
    echo "  --tmpfs \"$RUN_SECRETS\" \\"
    echo "  --bind-try /dev/null \"$KEYS_FILE\" \\"
    echo "  --bind \"$BASE\" \"$BASE\" \\"
    echo "  --setenv XDG_CONFIG_HOME \"$XDG_CONFIG\" \\"
    echo "  --setenv XDG_DATA_HOME \"$XDG_SHARE\" \\"
    echo "  --setenv XDG_STATE_HOME \"$XDG_STATE\" \\"
    echo "  --setenv XDG_CACHE_HOME \"$XDG_CACHE\" \\"
    echo "  # + $KEY_COUNT worktree *.key -> /dev/null binds (names withheld in dry-run)"
    echo "  opencode <args> ($ARGC arg(s) withheld from dry-run output per N5)"
    echo ""
    echo "## XDG TEMP MIRROR (ephemeral; $BASE_NOTE)"
    echo "export XDG_CONFIG_HOME=\"$XDG_CONFIG\""
    echo "export XDG_DATA_HOME=\"$XDG_SHARE\""
    echo "export XDG_STATE_HOME=\"$XDG_STATE\""
    echo "export XDG_CACHE_HOME=\"$XDG_CACHE\""
    echo "# seed: ~/.config/opencode + share/state/cache opencode dirs (if present)"
    echo "# persist covers the real ~/.config/opencode; temp mirror is ephemeral by design (N4)"
  }
}

# --- modes ----------------------------------------------------------------------
if [[ "$MODE" == "print" ]]; then
  if command -v bwrap >/dev/null 2>&1; then
    print_dry_run "found at $(command -v bwrap)"
  else
    print_dry_run "MISSING — backend needs pkgs.bubblewrap (see header N1); fallback preview only"
  fi
  exit 0
fi

if [[ "$MODE" == "nosandbox" ]]; then
  # Without bwrap there is no mask — refuse when key material is in the tree.
  if [[ "$KEY_COUNT" -gt 0 ]]; then
    echo "$PROG: DENY: $KEY_COUNT worktree *.key file(s) present (count only, names withheld);" >&2
    echo "$PROG: DENY: --no-sandbox cannot mask them without bwrap; move them out of the worktree" >&2
    exit 1
  fi
  echo "$PROG: note: --no-sandbox cannot shadow fixed-path secrets ($SOPS_DIR, $RUN_SECRETS);" >&2
  echo "$PROG: note: only worktree *.key triggers refusal; fixed paths stay visible (no bwrap)" >&2
  make_base
  seed_mirror
  export XDG_CONFIG_HOME="$XDG_CONFIG"
  export XDG_DATA_HOME="$XDG_SHARE"
  export XDG_STATE_HOME="$XDG_STATE"
  export XDG_CACHE_HOME="$XDG_CACHE"
  RC=0
  opencode "$@" || RC=$?
  cleanup_base
  exit "$RC"
fi

# --- bwrap exec mode ---------------------------------------------------------------
# install_ro dual-mode (nix-dba): immutable inputs via --ro-bind (/nix/store,
# /run/current-system, certs) while work surfaces stay rw ($PWD, $BASE,
# $HOME). No read-write access to the install tree by design.
# NOTE: --unshare-all needs a user namespace (works rootless on NixOS); if the
# kernel forbids it, bwrap fails loud — no silent unsandboxed fallback here.
if ! command -v bwrap >/dev/null 2>&1; then
  echo "$PROG: hint: bwrap not on PATH — backend needs nixpkgs pkgs.bubblewrap (see header N1)" >&2
  echo "$PROG: falling back to --print-only (clean degrade, nothing executed)" >&2
  print_dry_run "MISSING — backend needs pkgs.bubblewrap (see header N1); fallback preview only"
  exit 0
fi

make_base
seed_mirror
BWRAP_ARGV=(
  bwrap
  --unshare-all --die-with-parent
  --proc /proc --dev /dev
  --ro-bind /nix/store /nix/store
  --ro-bind-try /run/current-system /run/current-system
  --ro-bind-try /etc/resolv.conf /etc/resolv.conf
  --ro-bind-try /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
  --ro-bind-try /etc/passwd /etc/passwd
  --bind "$HOME_DIR" "$HOME_DIR"
  --bind-try "$PWD" "$PWD" --chdir "$PWD"
  --tmpfs "$SOPS_DIR"
  --tmpfs "$RUN_SECRETS"
  --bind-try /dev/null "$KEYS_FILE"
  --bind "$BASE" "$BASE"
  --setenv XDG_CONFIG_HOME "$XDG_CONFIG"
  --setenv XDG_DATA_HOME "$XDG_SHARE"
  --setenv XDG_STATE_HOME "$XDG_STATE"
  --setenv XDG_CACHE_HOME "$XDG_CACHE"
)
# Per-file worktree *.key masks: real binds only at exec time (names never
# appear in dry-run output). Shellcheck SC2034-adjacent use is intentional.
for _k in "${_key_hits[@]}"; do
  BWRAP_ARGV+=(--bind /dev/null "$PWD/${_k#./}")
done

# No `exec` here on purpose: the EXIT trap would not survive exec(), so run,
# capture rc, remove the ephemeral base, then exit (ephemeral by design, N4).
RC=0
"${BWRAP_ARGV[@]}" opencode "$@" || RC=$?
cleanup_base
exit "$RC"
