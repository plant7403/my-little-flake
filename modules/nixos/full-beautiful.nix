{
  config,
  lib,
  pkgs,
  ...
}:
with lib;

let
  cfg = config.modules.full-beautiful;
in
{
  options.modules.full-beautiful = {
    enable = mkEnableOption "Full-Beautiful specialisation: full performance, 100% CPU clamp, dual monitor, all services attached";

    # When true, also disable networking services (NetworkManager, tailscale, warp)
    # Default: false - keep networking for remote access
    disableNetworking = mkOption {
      type = types.bool;
      default = false;
      description = "Also disable NetworkManager, tailscale, and cloudflare-warp in full-beautiful";
    };

    # Additional services to keep off at boot (manual-start, never masked)
    extraDisabledServices = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Additional systemd service names to detach from boot targets in full-beautiful (units stay installed and manually startable)";
    };

    # User services to keep off at boot (manual-start, never masked)
    extraDisabledUserServices = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Additional systemd user service names to detach from boot targets in full-beautiful (units stay installed and manually startable)";
    };
  };

  config = mkIf cfg.enable {
    # ── Specialisation definition ──
    # Activated by: power-tier-switch full-beautiful
    # Restore auto-switching: power-tier-switch auto
    specialisation.full-beautiful.configuration = {
      # ═══ CPU CLAMP — RESTORE BASE ═══
      # 100% max perf on BAT, boost on, HWP dyn boost on, EPP performance,
      # performance platform profile. Explicitly mkForce so full-beautiful
      # overrides any tighter clamp left by a previous tier (basic-gui 50,
      # adv-tty 30, ultra-tty 5).
      services.tlp.settings = {
        CPU_MAX_PERF_ON_BAT = lib.mkForce 100;
        CPU_BOOST_ON_BAT = lib.mkForce 1;
        CPU_HWP_DYN_BOOST_ON_BAT = lib.mkForce 1;
        CPU_ENERGY_PERF_POLICY_ON_BAT = lib.mkForce "performance";
        PLATFORM_PROFILE_ON_BAT = lib.mkForce "performance";
      };

      # ═══ AGENT HARNESSES — ATTACHED TO BOOT ═══
      # Re-attach agent units to boot targets so they start automatically.
      # Override any `wantedBy = [ ]` set by a previous tier.
      systemd.services.ip-rotator-proxy.wantedBy = lib.mkForce [ "graphical.target" ];
      systemd.services.ip-warp-rotator.wantedBy = lib.mkForce [ "graphical.target" ];
      systemd.services.cloudflare-warp.wantedBy = lib.mkForce [ "graphical.target" ];
      systemd.user.services.herdr.wantedBy = lib.mkForce [ "graphical.target" ];

      # ═══ COMPOSITOR — FULL GUI (niri stays ON, dual monitor) ═══
      # full-beautiful keeps niri running with the full display:
      # dual monitor (eDP-1 + HDMI-A-1), animations on, blur passes 3,
      # video wallpaper (mpvpaper xor awww), wluma full, stylix transparency full.
      # The niri config itself is Home-Manager-managed; the display-tier spec
      # for full-beautiful is the base config in home-manager/niri.nix.
      # niri stays startable by hand: `systemctl --user start niri`.

      # ═══ BLUETOOTH — RESTORE BASE ═══
      # Restore bluetooth power-on-boot (a previous tier may have forced it off)
      hardware.bluetooth.powerOnBoot = lib.mkForce true;

      # ═══ USB AUTOSUSPEND — RESTORE BASE ═══
      # Restore default USB autosuspend behavior (a previous tier may have
      # forced it on aggressively)
      services.tlp.settings.USB_AUTOSUSPEND = lib.mkForce 0;

      # ═══ RADIOS — RESTORE BASE ═══
      # Don't disable bluetooth/wwan at startup (a previous tier may have)
      services.tlp.settings.DEVICES_TO_DISABLE_ON_STARTUP = lib.mkForce "";

      # ═══ OPTIONAL: DISABLE NETWORKING ═══
      # If enabled, also disable NetworkManager and tailscale
    }
    // lib.optionalAttrs cfg.disableNetworking {
      systemd.services.NetworkManager.enable = lib.mkForce false;
      systemd.services.tailscale.enable = lib.mkForce false;
      # cloudflare-warp already re-attached above
    }
    // lib.optionalAttrs (cfg.extraDisabledServices != [ ]) {
      systemd.services = lib.mkForce (
        builtins.listToAttrs (
          map (name: {
            name = name;
            value = {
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
    environment.etc."full-beautiful-help.txt" = {
      text = ''
        ═══════════════════════════════════════════════════════════
        FULL-BEAUTIFUL MODE — Full Performance (100% CPU, Dual Monitor)
        ═══════════════════════════════════════════════════════════

        ACTIVATION
          power-tier-switch full-beautiful  # Enter the full-beautiful specialisation (100% CPU, dual monitor)
          power-tier-switch auto            # Restore automatic AC/BAT switching

        ON-DEMAND SERVICES (attached to boot — start automatically)
          # System services:
          #   cloudflare-warp     # WARP tunnel (SOCKS5 :40000)
          #   ip-warp-rotator     # WARP rotation loop (:8001 status)
          #   ip-rotator-proxy    # Opencode proxy with rotating WARP
          # User services:
          #   herdr               # Herdr agent dashboard
          #   niri                # Graphical compositor (runs in full-beautiful)

        SHALLOWER / DEEPER
          power-tier-switch basic-gui    # Efficient desktop (50% CPU, single monitor)
          power-tier-switch adv-tty      # Minimal GUI (30% CPU clamp)
          power-tier-switch ultra-tty    # Extreme battery (5% CPU, TUI only)

        TIER CYCLE
          power-tier-switch cycle      # ultra-tty → adv-tty → basic-gui → full-beautiful

        STATUS
          power-tier-switch status     # Show current tier + TLP mode

        DISPLAY TIER (full-beautiful = base config)
          • Dual monitor: eDP-1 (0,840) + HDMI-A-1 (portrait 1920,0)
          • Animations on, blur passes 3
          • Video wallpaper (mpvpaper xor awww — one video source)
          • wluma full, stylix transparency full
          • VRR on
          • `niri msg output HDMI-A-1 enable` + position restore applied
            automatically by `power-tier-switch full-beautiful`

        NOTES
        • TLP enters MANUAL mode after power-tier-switch full-beautiful/basic-gui
        • Run 'power-tier-switch auto' to restore automatic AC/BAT switching
        • Critical USB devices protected by denylist (YubiKey, RTL8812AU wifi, fingerprint)
        • Bluetooth on at boot
        • Wifi stays on for remote access

        ═══════════════════════════════════════════════════════════
      '';
      mode = "0644";
    };
  };
}
