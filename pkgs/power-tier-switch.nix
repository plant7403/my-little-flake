{
  lib,
  writeShellApplication,
  coreutils,
  libnotify,
  brightnessctl,
  tlp,
}:
writeShellApplication {
  name = "power-tier-switch";
  runtimeInputs = [
    coreutils
    libnotify
    brightnessctl
    tlp
  ];
  text = ''
    # power-tier-switch — manual battery-profile tier switching (battery-profiles todo 8).
    # All four tiers are NixOS specialisations: ultra-tty, adv-tty, basic-gui,
    # and full-beautiful are each ENTERED by running switch-to-configuration
    # from inside the specialisation's own /run tree (a specialisation has no
    # systemd target — see nixos/modules/system/activation/specialisation.nix).
    # That re-activates /etc from the tier's extended configuration, so its
    # services.tlp.settings and its `wantedBy = [ ]` detach of the agent units
    # take effect together. The tlp(8) CLI accepts bat|ac —
    # performance|balanced|power-saver are UPower/noctalia profile names, NOT tlp
    # args, and are refused with an explanatory error.
    #
    # 'tlp bat' is re-applied explicitly after every switch on purpose: a unit
    # restart is not guaranteed by switch-to-configuration, so the freshly
    # written /etc/tlp.conf has to be applied by hand.
    #
    # MANUAL-mode warning: 'tlp bat' / 'tlp ac' force MANUAL mode — TLP then
    # ignores power-source (AC/BAT) changes until reboot or 'tlp start'.
    # This helper does NOT auto-restore after forcing a tier (restoring would
    # immediately undo the tier on a mismatched power source). Auto-switching
    # is restored explicitly via 'power-tier-switch auto', which re-activates
    # the PARENT configuration and then runs 'tlp start'.
    set -u

    STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/power-tier-switch"
    STATE_FILE="$STATE_DIR/tier"
    # Cycle order locked by plan: ultra -> adv -> basic -> full -> (wrap) ultra.
    usage() {
      cat <<'USAGE'
    usage: power-tier-switch {ultra-tty|adv-tty|basic-gui|full-beautiful|cycle|auto|status} [--help]

      ultra-tty       enter the ultra-tty specialisation: 5% CPU clamp, TUI only,
                      agent units detached from boot (then tlp bat)
      adv-tty         enter the adv-tty specialisation: 30% CPU clamp, minimal
                      GUI, agent units detached from boot (then tlp bat)
      basic-gui       enter the basic-gui specialisation: efficient desktop (50%
                      CPU clamp, single display, bluetooth off, USB autosuspend,
                      agent units detached, then tlp bat)
      full-beautiful  enter the full-beautiful specialisation: full performance
                      (100% CPU, dual display, bluetooth on, USB autosuspend off,
                      agent units re-attached, then tlp ac)
      cycle           advance ultra->adv->basic->full (wraps), tracked in
                      ~/.local/state/power-tier-switch/tier
      auto            leave the tier: re-activate the PARENT configuration, then
                      restore automatic AC/BAT switching (tlp start)
      status          show TLP mode + recorded tier

    BRIGHTNESS
      Saving tiers also dim the panel via brightnessctl: ultra-tty 5%, adv-tty 15%,
      basic-gui 30%. The prior level is stashed on first entry and restored by
      full-beautiful and auto.

    SPECIALISATIONS (ultra-tty, adv-tty)
      Entering one of those tiers runs
        sudo -n /run/current-system/specialisation/<tier>/bin/switch-to-configuration test
      which re-activates /etc from the tier's extended configuration, so its
      services.tlp.settings and its `wantedBy = [ ]` detach of the agent units
      (cloudflare-warp, ip-warp-rotator, ip-rotator-proxy, herdr, niri) take
      effect in one go. A specialisation has no systemd target — that command
      is the only supported way in. 'tlp bat' is re-applied explicitly after the
      switch because a unit restart on activation is not guaranteed.
      basic-gui and full-beautiful each have their own NixOS specialisation:
      entering one runs switch-to-configuration test from inside the tier's
      /run tree, then 'tlp bat|ac' is re-applied. The specialisation applies the
      CPU clamp, detaches/re-attaches agent units, and sets bluetooth/USB/radio
      policy — all in one go.

    LEAVING A TIER — AND WHY A REBOOT IS THE CLEAN EXIT
      'auto' runs
        sudo -n /run/current-system/bin/switch-to-configuration switch
      which re-activates the parent configuration — undoing the specialisation's
      tlp settings and re-attaching the units its `wantedBy = [ ]` detached —
      and then runs 'tlp start' to clear MANUAL mode. It is the documented way
      out, but it swaps the configuration under a still-running system, so a
      reboot is the clean exit: it is the only way to guarantee that no
      specialisation-scoped unit or process keeps the tier's configuration.

    MANUAL-mode warning: tlp bat|ac enters MANUAL mode — TLP ignores
    power-source changes until reboot or 'tlp start'. After forcing a tier,
    run 'power-tier-switch auto' to hand control back to automatic switching.

    the switches and tlp need root, so this helper calls 'sudo -n ...'
    (fail-fast, no TTY prompt, so keybind invocation never hangs). Keybind use
    needs the passwordless sudo rules wired in modules/nixos/power.nix; from a
    terminal you can also run the same commands with plain 'sudo'.

    performance|balanced|power-saver are NOT accepted: those are
    UPower/noctalia power-profile names ('noctalia msg power-set'), not tlp
    arguments. This helper only ever passes bat|ac (plus 'start') to tlp.
    USAGE
    }

    note() {
      command -v notify-send >/dev/null 2>&1 && notify-send "power-tier-switch" "$1" || true
      echo "power-tier-switch: $1"
    }

    # Absolute switch paths. /run/current-system survives rebuilds (a
    # /nix/store/…-nixos-system-… path would not). The sudoers rules that make
    # these work live in modules/nixos/power.nix and are scoped to these exact
    # paths AND to the exact action argument: switch-to-configuration is a shell
    # script, and sudo only passes arguments to a script when the sudoers entry
    # spells them out.
    SPEC_ROOT="/run/current-system/specialisation"
    PARENT_SWITCH="/run/current-system/bin/switch-to-configuration"

    run_sudo_failfast() {
      # Fail-fast sudo: never block on a password prompt under a keybind.
      # NOTE: rc is captured in the else branch — a bare 'if' with a false
      # condition and no else returns 0, so 'rc=$?' after 'fi' would lie.
      if sudo -n "$@"; then
        return 0
      else
        rc=$?
        echo "power-tier-switch: 'sudo -n $*' failed (rc=$rc)." >&2
        echo "  From a terminal run: sudo $*" >&2
        echo "  Keybind use needs a passwordless sudo rule for it (modules/nixos/power.nix)." >&2
        return $rc
      fi
    }

    run_tlp() {
      run_sudo_failfast tlp "$@"
    }

    record_tier() {
      mkdir -p "$STATE_DIR"
      printf '%s\n' "$1" > "$STATE_FILE"
    }

    apply_tier() {
      tier="$1"
      case "$tier" in
        ultra-tty | adv-tty)
          # Enter the specialisation FIRST — it rewrites /etc from the tier's
          # extended config, which is what applies the CPU clamp and detaches
          # the on-demand units. A failed switch aborts the tier change and the
          # tier is NOT recorded: the config was never activated, so claiming
          # otherwise would make 'cycle' and 'status' lie.
          run_sudo_failfast "$SPEC_ROOT/$tier/bin/switch-to-configuration" test || return 1
          run_tlp bat || return 1
          ;;
        basic-gui)
          # Enter the basic-gui specialisation (rewrites /etc from its extended
          # config: CPU clamp 50%, agents detached, bluetooth off, USB autosuspend).
          # Then tlp bat applies the power profile. A failed switch aborts and the
          # tier is NOT recorded.
          run_sudo_failfast "$SPEC_ROOT/basic-gui/bin/switch-to-configuration" test || return 1
          run_tlp bat || return 1
          ;;
        full-beautiful)
          # Enter the full-beautiful specialisation (restores full CPU, re-attaches
          # all agent units, bluetooth on, USB autosuspend off). Then tlp ac.
          run_sudo_failfast "$SPEC_ROOT/full-beautiful/bin/switch-to-configuration" test || return 1
          run_tlp ac || return 1
          ;;
        *)
          echo "power-tier-switch: unknown tier '$tier'" >&2
          return 2
          ;;
      esac
      record_tier "$tier"
      apply_display_tier "$tier"
      case "$tier" in
        full-beautiful) apply_brightness restore ;;
        *) apply_brightness "$tier" ;;
      esac
      note "$tier applied (MANUAL mode — run 'power-tier-switch auto' to leave it)"
    }

    # Reconfigure the niri display layout to match the tier.
    # niri may not be running (TUI-only tiers), so every call is guarded.
    apply_display_tier() {
      tier="$1"
      case "$tier" in
        basic-gui)
          # Single internal panel: disable HDMI-A-1, reset eDP-1 position
          command -v niri >/dev/null 2>&1 && niri msg output HDMI-A-1 disable 2>/dev/null || true
          command -v niri >/dev/null 2>&1 && niri msg output eDP-1 position 0,0 2>/dev/null || true
          ;;
        full-beautiful)
          # Restore dual-monitor layout: enable HDMI-A-1, set positions
          command -v niri >/dev/null 2>&1 && niri msg output HDMI-A-1 enable 2>/dev/null || true
          command -v niri >/dev/null 2>&1 && niri msg output HDMI-A-1 position 1920,0 2>/dev/null || true
          command -v niri >/dev/null 2>&1 && niri msg output eDP-1 position 0,840 2>/dev/null || true
          ;;
      esac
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
      # Leaving a tier re-activates the PARENT configuration first: that undoes
      # the specialisation's services.tlp.settings and re-attaches the units its
      # `wantedBy = [ ]` detached. Then 'tlp start' re-applies the profile
      # matching the CURRENT power source and clears MANUAL mode — automatic
      # AC/BAT switching resumes.
      run_sudo_failfast "$PARENT_SWITCH" switch || return 1
      run_tlp start || return 1
      # Tier is gone: drop the recorded state so 'cycle' restarts at ultra-tty
      # and 'status' reports unknown instead of a tier that is no longer active.
      rm -f "$STATE_FILE"
      apply_brightness restore
      note "parent configuration re-activated, automatic AC/BAT switching restored (tlp start)"
    }

    # Panel brightness per tier. The pre-saving level is stashed on first entry
    # into a saving tier (never overwritten while still in one, so cycling
    # ultra->adv->basic keeps the ORIGINAL level) and restored on
    # full-beautiful / auto. brightnessctl failures never abort a tier change.
    BRIGHT_FILE="$STATE_DIR/brightness"
    apply_brightness() {
      command -v brightnessctl >/dev/null 2>&1 || return 0
      case "$1" in
        ultra-tty | adv-tty | basic-gui)
          mkdir -p "$STATE_DIR"
          [ -f "$BRIGHT_FILE" ] || brightnessctl -m 2>/dev/null | cut -d, -f4 > "$BRIGHT_FILE" || true
          case "$1" in
            ultra-tty) level="5%" ;;
            adv-tty) level="15%" ;;
            *) level="30%" ;;
          esac
          # --min-value=1 clamps so the panel never goes fully black.
          brightnessctl --min-value=1 set "$level" >/dev/null 2>&1 || true
          ;;
        restore)
          if [ -s "$BRIGHT_FILE" ]; then
            brightnessctl set "$(cat "$BRIGHT_FILE")" >/dev/null 2>&1 || true
          fi
          rm -f "$BRIGHT_FILE"
          ;;
      esac
    }

    do_status() {
      recorded="unknown"
      [ -f "$STATE_FILE" ] && recorded="$(cat "$STATE_FILE" 2>/dev/null || true)"
      # Visual tier indicator — the first thing status shows.
      case "$recorded" in
        ultra-tty)
          echo "active tier: ▮ ultra-tty  (5% CPU, TUI only, extreme battery)"
          ;;
        adv-tty)
          echo "active tier: ▱ adv-tty  (30% CPU, minimal GUI)"
          ;;
        basic-gui)
          echo "active tier: △ basic-gui  (50% CPU, single display)"
          ;;
        full-beautiful)
          echo "active tier: ◕ full-beautiful  (100% CPU, full display)"
          ;;
        *)
          echo "active tier: ○ automatic AC/BAT switching  (no tier locked)"
          ;;
      esac
      echo ""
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
    description = "Manual battery-profile tier switching: enter the ultra-tty/adv-tty NixOS specialisations, map basic-gui/full-beautiful to tlp bat|ac, leave a tier by re-activating the parent configuration (battery-profiles todo 8)";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "power-tier-switch";
  };
}
