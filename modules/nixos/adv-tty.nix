{
  config,
  lib,
  pkgs,
  ...
}:
with lib;

let
  cfg = config.modules.adv-tty;
in
{
  options.modules.adv-tty = {
    enable = mkEnableOption "Advanced TTY specialisation: battery saving with minimal GUI, agents on-demand";

    # When true, also disable networking services (NetworkManager, tailscale, warp)
    # Default: false - keep networking for remote access
    disableNetworking = mkOption {
      type = types.bool;
      default = false;
      description = "Also disable NetworkManager, tailscale, and cloudflare-warp in adv-tty";
    };

    # Additional services to disable (module names)
    extraDisabledServices = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Additional systemd service names to disable in adv-tty";
    };

    # User services to disable
    extraDisabledUserServices = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Additional systemd user service names to disable in adv-tty";
    };
  };

  config = mkIf cfg.enable {
    # ── Specialisation definition ──
    # Activated by: power-tier-switch adv-tty
    # Restore auto-switching: power-tier-switch auto
    specialisation.adv-tty.configuration = {
      # ═══ CPU CLAMP ═══
      # 30% max perf, boost off, HWP dyn boost off, EPP power, low-power platform profile
      # Reads from config.modules.power.ttyPerfTiers.tty
      # Priority 1200: wins over base (1000), loses to ultra-tty mkForce (1500)
      services.tlp.settings = {
        CPU_MAX_PERF_ON_BAT = lib.mkOverride 1200 (
          config.modules.power.ttyPerfTiers.tty.cpuMaxPerfOnBat or 30
        );
        CPU_BOOST_ON_BAT = lib.mkOverride 1200 0;
        CPU_HWP_DYN_BOOST_ON_BAT = lib.mkOverride 1200 (
          config.modules.power.ttyPerfTiers.tty.hwpDynBoostOnBat or 0
        );
        CPU_ENERGY_PERF_POLICY_ON_BAT = lib.mkOverride 1200 "power";
        PLATFORM_PROFILE_ON_BAT = lib.mkOverride 1200 "low-power";
      };

      # ═══ AGENT HARNESSES — ON-DEMAND (INSTALLED, OFF AT BOOT) ═══
      # Units stay installed but are detached from boot targets; start by hand:
      #   sudo systemctl start cloudflare-warp ip-warp-rotator ip-rotator-proxy
      #   systemctl --user start herdr
      # Deliberately NOT `enable = false`: NixOS renders that as an EMPTY unit
      # file, which systemd reports as `masked`, so `systemctl start` refuses.
      # `wantedBy = [ ]` keeps the unit startable while starting nothing.
      # herdr is a USER unit (modules/nixos/herdr.nix defines only
      # systemd.user.services.herdr); a system-level herdr line would only
      # produce a masked phantom, so it is not set here.
      # opencode-web is Home-Manager-managed (programs.opencode.web in
      # home-manager/opencode.nix): a system specialisation cannot detach it.
      # Stop it by hand when needed: `systemctl --user stop opencode-web`.
      systemd.services.ip-rotator-proxy.wantedBy = lib.mkForce [ ];
      systemd.services.ip-warp-rotator.wantedBy = lib.mkForce [ ];
      systemd.services.cloudflare-warp.wantedBy = lib.mkForce [ ];
      systemd.user.services.herdr.wantedBy = lib.mkForce [ ];

      # ═══ COMPOSITOR — MINIMAL GUI (single monitor, no video wallpaper) ═══
      # niri stays enabled but with basic-gui display tier applied
      # This allows a minimal graphical environment while saving power

      # ═══ BLUETOOTH OFF ═══
      # power.nix sets powerOnBoot=false with mkForce; reinforce here
      hardware.bluetooth.powerOnBoot = lib.mkForce false;

      # ═══ USB AUTOSUSPEND — AGGRESSIVE ═══
      # All USB autosuspend on (denylist in power.nix protects critical devices)
      services.tlp.settings.USB_AUTOSUSPEND = lib.mkOverride 1200 1;

      # ═══ RADIOS — WIFI ONLY ═══
      # Keep wifi for remote access; disable bluetooth, wwan
      services.tlp.settings.DEVICES_TO_DISABLE_ON_STARTUP = lib.mkOverride 1200 "bluetooth wwan";

      # ═══ OPTIONAL: DISABLE NETWORKING ═══
      # If enabled, also disable NetworkManager and tailscale for maximum savings
      # (keeps loopback + existing connections; new connections need manual start)
    }
    // lib.optionalAttrs cfg.disableNetworking {
      systemd.services.NetworkManager.enable = lib.mkForce false;
      systemd.services.tailscale.enable = lib.mkForce false;
      # cloudflare-warp already disabled above
    }
    // lib.optionalAttrs (cfg.extraDisabledServices != [ ]) {
      systemd.services = lib.mkForce (
        builtins.listToAttrs (
          map (name: {
            name = name;
            value = {
              # Same rule as the on-demand block above: `enable = false` renders
              # an empty unit file that systemd reports as masked, so the unit
              # could never be started by hand. `wantedBy = [ ]` detaches it from
              # boot targets and keeps it startable.
              wantedBy = [ ];
            };
          }) cfg.extraDisabledServices
        )
      );
    }
    // lib.optionalAttrs (cfg.extraDisabledUserServices != [ ]) {
      systemd.user.services = lib.mkForce (
        builtins.listToAttrs (
          map (name: {
            name = name;
            value = {
              wantedBy = [ ];
            };
          }) cfg.extraDisabledUserServices
        )
      );
    };

    # ═══ HELPER: on-demand service starters ═══
    # These commands work in adv-tty to start agents manually
    environment.etc."adv-tty-help.txt" = {
      text = ''
        ══════════════════════════════════════════════════════════
        ADV-TTY MODE — Battery Saving with Minimal GUI
        ══════════════════════════════════════════════════════════

        ACTIVATION
          power-tier-switch adv-tty      # Enter adv-tty mode (30% CPU, minimal GUI)
          power-tier-switch auto         # Restore automatic AC/BAT switching

        ON-DEMAND SERVICES (installed, off at boot — start manually when needed)
          # System services (need sudo; start warp first, proxy last):
          sudo systemctl start cloudflare-warp     # WARP tunnel (SOCKS5 :40000)
          sudo systemctl start ip-warp-rotator     # WARP rotation loop (:8001 status)
          sudo systemctl start ip-rotator-proxy    # Opencode proxy with rotating WARP

          # User services (no sudo):
          systemctl --user start herdr             # Herdr agent dashboard

        STOPPING WHAT THE MODE CANNOT DETACH
          systemctl --user stop opencode-web       # HM-managed daemon, stop by hand

        RESTORE FULL GUI / GO DEEPER
          power-tier-switch basic-gui    # Efficient desktop (50% CPU, single monitor)
          power-tier-switch full-beautiful  # Full performance (100% CPU, dual monitor)
          power-tier-switch ultra-tty    # Extreme battery (5% CPU, TUI only)

        TIER CYCLE
          power-tier-switch cycle      # ultra-tty → adv-tty → basic-gui → full-beautiful

        STATUS
          power-tier-switch status     # Show current tier + TLP mode

        NOTES
        • TLP enters MANUAL mode after power-tier-switch adv-tty/basic-gui/full-beautiful
        • Run 'power-tier-switch auto' to restore automatic AC/BAT switching
        • Critical USB devices protected by denylist (YubiKey, RTL8812AU wifi, fingerprint)
        • Bluetooth off at boot; run 'bluetoothctl power on' to enable
        • Wifi stays on for remote access; disable with 'nmcli radio wifi off' if needed
        • niri compositor stays ON with basic-gui display tier (single monitor, no video wallpaper)

        ══════════════════════════════════════════════════════════
      '';
      mode = "0644";
    };
  };
}
