#!/usr/bin/env bash
# yubikey-sk-generate.sh — owner-run generator for resident ed25519-sk SSH keys.
#
# Bead: my-little-flake-q4bd.2 (Phase 2)
#
# The agent NEVER runs this. The owner runs it: the YubiKey PIN and the touch
# ceremonies cannot be automated. Every step is guarded with [ -e ] so the
# script is idempotent and safe to re-run at any time, including nightly by a
# backup job that has no YubiKey attached.
#
# Usage:
#   scripts/yubikey-sk-generate.sh              # preflight + generate all missing
#   scripts/yubikey-sk-generate.sh preflight    # preflight only, no keys
#   scripts/yubikey-sk-generate.sh list         # show what exists / is missing
#
# Safe-by-construction rules baked in:
#   - Never overwrites an existing key file.
#   - Never touches the three pre-existing SK credentials: ~/.ssh/git_sk,
#     ~/.ssh/pak-academy-sk, ~/.ssh/authorized_keys.
#   - Private keys get mode 600 via ssh-keygen plus an explicit chmod.
#   - Nothing outside ~/.ssh is written.

set -euo pipefail

SSH_DIR="${HOME}/.ssh"
MODE="${1:-generate}"

# The 8 new resident SK keys. Names are fixed by the bead; do not rename.
# Order matters only for readability: hosts first, then services.
KEYS=(
  stellar
  pluto
  avf
  pak-academy
  cluster
  git-personal
  github
  42school
)

# Keys that already exist and must keep working. The script never generates,
# overwrites, removes, or re-permissions these.
PROTECTED=(
  "${SSH_DIR}/git_sk"
  "${SSH_DIR}/pak-academy-sk"
  "${SSH_DIR}/authorized_keys"
)

log() { printf '%s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*" >&2; }
die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

# ---------------------------------------------------------------------------
# preflight — checks that must pass before any key is generated.
# Every check is read-only. None of them performs a PIN prompt or a write to
# the YubiKey.
# ---------------------------------------------------------------------------
preflight() {
  local fail=0

  log "=== preflight ==="

  if command -v ykman >/dev/null 2>&1; then
    log "ykman:  $(ykman --version 2>/dev/null || echo 'version unreadable')"
  else
    warn "ykman not on PATH — cannot verify YubiKey presence"
    fail=1
  fi

  if command -v ssh-keygen >/dev/null 2>&1; then
    log "ssh-keygen: $(command -v ssh-keygen)"
  else
    warn "ssh-keygen not on PATH"
    fail=1
  fi

  # ykman info is read-only: it prints the device summary (serial, FIDO2
  # support, PIN state, resident-credential count) without touching the key.
  if command -v ykman >/dev/null 2>&1; then
    log "--- ykman info ---"
    if ykman info 2>&1; then
      log "--- end ykman info ---"
    else
      warn "ykman info failed — is the YubiKey unplugged?"
      fail=1
    fi

    # The owner must have set a FIDO2 PIN. ykman refuses to create resident
    # credentials without one, so a clear message here beats a mid-loop
    # failure after 3 touches. `ykman info` does NOT report PIN state; the
    # FIDO2 application status does (`ykman fido info`, read-only).
    if ykman fido info 2>/dev/null | grep -q "attempt(s) remaining"; then
      log "PIN: set"
    else
      warn "FIDO2 PIN not detected — set one with: ykman fido access change-pin"
      fail=1
    fi

    # Presence + PIN-path proof (PIN-gated inventory, read-only: lists resident
    # credentials, changes nothing). Entering the PIN here also unlocks the
    # rest of the run. There is deliberately no separate "touch demo":
    # ykman has no touch-test subcommand, and the first ssh-keygen below IS
    # the touch test (it fails loudly if nobody touches).
    log "--- existing FIDO2 credentials (read-only, PIN-gated) ---"
    ykman fido credentials list 2>&1 || warn "could not list FIDO2 credentials"
  fi

  if [ "$fail" -ne 0 ]; then
    die "preflight failed — fix the warnings above, then re-run"
  fi
  log "preflight: OK"
}

# ---------------------------------------------------------------------------
# status — what exists, what is missing. Pure read.
# ---------------------------------------------------------------------------
status() {
  log "=== key status ==="
  log "ssh dir: ${SSH_DIR}"
  for name in "${KEYS[@]}"; do
    local priv="${SSH_DIR}/id_${name}_sk"
    local pub="${priv}.pub"
    if [ -e "$priv" ] && [ -e "$pub" ]; then
      log "  present   id_${name}_sk (private + public)"
    elif [ -e "$priv" ]; then
      warn "  PARTIAL   id_${name}_sk (private without public — re-run to complete)"
    else
      log "  MISSING   id_${name}_sk"
    fi
  done

  log "--- protected (never touched by this script) ---"
  local p
  for p in "${PROTECTED[@]}"; do
    if [ -e "$p" ]; then
      log "  present   ${p}"
    else
      warn "  MISSING   ${p}  (expected — was there before this script)"
    fi
  done
}

# ---------------------------------------------------------------------------
# generate — one key per name, skip-if-exists, owner touches the YubiKey.
# ---------------------------------------------------------------------------
generate_one() {
  local name="$1"
  local priv="${SSH_DIR}/id_${name}_sk"
  local pub="${priv}.pub"

  if [ -e "$priv" ] || [ -e "$pub" ]; then
    log "skip  ${name}: already exists (${priv})"
    return 0
  fi

  log "gen   ${name}"
  log "      -> touch your YubiKey when the key blinks"
  # -N '' : no passphrase. The private half never leaves the YubiKey, so a
  #         passphrase would only add a second factor the hardware cannot
  #         check. The PIN is the guard.
  # -O resident : credential is created on the YubiKey, not derived from it.
  if ! ssh-keygen -t ed25519-sk -O resident -C "$name" -f "$priv" -N ''; then
    die "ssh-keygen failed for ${name} — left any partial file in place, inspect ${priv}* before re-running"
  fi
  chmod 600 "$priv"
  chmod 644 "$pub"
  log "done  ${name}"
}

generate() {
  mkdir -p "$SSH_DIR"
  chmod 700 "$SSH_DIR"

  preflight
  status

  local name
  local to_gen=()
  for name in "${KEYS[@]}"; do
    if [ -e "${SSH_DIR}/id_${name}_sk" ] || [ -e "${SSH_DIR}/id_${name}_sk.pub" ]; then
      continue
    fi
    to_gen+=("$name")
  done

  if [ "${#to_gen[@]}" -eq 0 ]; then
    log ""
    log "all ${#KEYS[@]} keys already present — nothing to do. Nothing was modified."
    return 0
  fi

  log ""
  log "generating ${#to_gen[@]} key(s): ${to_gen[*]}"
  for name in "${to_gen[@]}"; do
    generate_one "$name"
  done

  log ""
  status
  log ""
  log "All keys generated. Next: upload each .pub per"
  log ".omo/evidence/yubikey-sk-sops/upload-checklist.md"
  log ""
  log "Recovery notes (resident keys live on the YubiKey, not on disk):"
  log "  ykman fido credentials list         # what is on the key"
  log "  ssh-keygen -K -f <keyfile>          # reload resident creds after a reboot"
  log "Note: if the YubiKey is lost, the private halves are unrecoverable."
}

case "$MODE" in
  preflight)
    preflight
    ;;
  list | status)
    status
    ;;
  generate | all)
    generate
    ;;
  *)
    die "unknown mode '${MODE}' — expected preflight | list | generate"
    ;;
esac