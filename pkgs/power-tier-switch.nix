{
  lib,
  writeShellApplication,
  coreutils,
  libnotify,
  tlp,
}:
writeShellApplication {
  name = "power-tier-switch";
  runtimeInputs = [
    coreutils
    libnotify
    tlp
  ];
  text = ''
    # power-tier-switch — manual battery-profile tier switching (battery-profiles todo 8).
    # Maps the four tiers to 'tlp bat|ac' ONLY. The tlp(8) CLI accepts bat|ac —
    # performance|balanced|power-saver are UPower/noctalia profile names, NOT tlp
    # args, and are refused with an explanatory error.
    #
    # MANUAL-mode warning: 'tlp bat' / 'tlp ac' force MANUAL mode — TLP then
    # ignores power-source (AC/BAT) changes until reboot or 'tlp start'.
    # This helper does NOT auto-restore after forcing a tier (restoring would
    # immediately undo the tier on a mismatched power source). Auto-switching
    # is restored explicitly via 'power-tier-switch auto' (= 'tlp start').
    set -u

    STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/power-tier-switch"
    STATE_FILE="$STATE_DIR/tier"
    # Cycle order locked by plan: ultra -> adv -> basic -> full -> (wrap) ultra.
    usage() {
      cat <<'USAGE'
    usage: power-tier-switch {ultra-tty|adv-tty|basic-gui|full-beautiful|cycle|auto|status} [--help]

      ultra-tty       force lowest-power mode now  (tlp bat)
      adv-tty         force tty power-saver mode   (tlp bat)
      basic-gui       force efficient desktop mode (tlp bat)
      full-beautiful  force full-performance mode  (tlp ac)
      cycle           advance ultra->adv->basic->full (wraps), tracked in
                      ~/.local/state/power-tier-switch/tier
      auto            restore automatic AC/BAT switching (tlp start)
      status          show TLP mode + recorded tier

    MANUAL-mode warning: tlp bat|ac enters MANUAL mode — TLP ignores
    power-source changes until reboot or 'tlp start'. After forcing a tier,
    run 'power-tier-switch auto' to hand control back to automatic switching.

    tlp needs root: this helper calls 'sudo -n tlp ...' (fail-fast, no TTY
    prompt, so keybind invocation never hangs). Keybind use needs a
    passwordless sudo rule for tlp (wired with the tier specialisations);
    from a terminal you can also run 'sudo tlp bat|ac' directly.

    performance|balanced|power-saver are NOT accepted: those are
    UPower/noctalia power-profile names ('noctalia msg power-set'), not tlp
    arguments. This helper only ever passes bat|ac (plus 'start') to tlp.
    USAGE
    }

    note() {
      command -v notify-send >/dev/null 2>&1 && notify-send "power-tier-switch" "$1" || true
      echo "power-tier-switch: $1"
    }

    run_tlp() {
      # Fail-fast sudo: never block on a password prompt under a keybind.
      # NOTE: rc is captured in the else branch — a bare 'if' with a false
      # condition and no else returns 0, so 'rc=$?' after 'fi' would lie.
      if sudo -n tlp "$@"; then
        return 0
      else
        rc=$?
        echo "power-tier-switch: 'sudo -n tlp $*' failed (rc=$rc)." >&2
        echo "  From a terminal run: sudo tlp $*" >&2
        echo "  Keybind use needs a passwordless sudo rule for tlp (tier specialisations wire this)." >&2
        return $rc
      fi
    }

    record_tier() {
      mkdir -p "$STATE_DIR"
      printf '%s\n' "$1" > "$STATE_FILE"
    }

    apply_tier() {
      case "$1" in
        ultra-tty | adv-tty | basic-gui)
          run_tlp bat || return 1
          ;;
        full-beautiful)
          run_tlp ac || return 1
          ;;
        *)
          echo "power-tier-switch: unknown tier '$1'" >&2
          return 2
          ;;
      esac
      record_tier "$1"
      note "$1 applied (MANUAL mode — run 'power-tier-switch auto' to restore auto-switching)"
    }

    do_cycle() {
      current=""
      [ -f "$STATE_FILE" ] && current="$(cat "$STATE_FILE" 2>/dev/null || true)"
      next="ultra-tty"
      case "$current" in
        ultra-tty) next="adv-tty" ;;
        adv-tty) next="basic-gui" ;;
        basic-gui) next="full-beautiful" ;;
        full-beautiful) next="ultra-tty" ;;
        "") next="ultra-tty" ;;
        *)
          echo "power-tier-switch: state file holds unknown tier '$current', resetting to ultra-tty" >&2
          next="ultra-tty"
          ;;
      esac
      apply_tier "$next"
    }

    do_auto() {
      # 'tlp start' re-applies the profile matching the CURRENT power source
      # and clears MANUAL mode — automatic AC/BAT switching resumes.
      run_tlp start || return 1
      note "automatic AC/BAT switching restored (tlp start)"
    }

    do_status() {
      recorded="unknown"
      [ -f "$STATE_FILE" ] && recorded="$(cat "$STATE_FILE" 2>/dev/null || true)"
      echo "recorded tier: ''${recorded:-unknown}"
      if command -v tlp-stat >/dev/null 2>&1; then
        tlp-stat -s 2>/dev/null | grep -iE "mode|state|tlp " || true
      else
        echo "tlp-stat not on PATH"
      fi
    }

    case "''${1:-}" in
      -h | --help | help) usage ;;
      ultra-tty | adv-tty | basic-gui | full-beautiful) apply_tier "$1" ;;
      cycle) do_cycle ;;
      auto) do_auto ;;
      status) do_status ;;
      performance | balanced | power-saver)
        echo "power-tier-switch: '$1' is a UPower/noctalia power-profile name, NOT a tlp argument." >&2
        echo "  tlp only accepts bat|ac. Use one of: ultra-tty adv-tty basic-gui full-beautiful" >&2
        echo "  (or 'noctalia msg power-set $1' for the UPower profile path)." >&2
        exit 2
        ;;
      "")
        usage
        exit 2
        ;;
      *)
        echo "power-tier-switch: unknown argument '$1'" >&2
        usage
        exit 2
        ;;
    esac
  '';
  meta = with lib; {
    description = "Manual battery-profile tier switching: map ultra-tty/adv-tty/basic-gui/full-beautiful to tlp bat|ac (battery-profiles todo 8)";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "power-tier-switch";
  };
}
