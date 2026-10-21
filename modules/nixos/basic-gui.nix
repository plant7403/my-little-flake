{
  config,
  lib,
  pkgs,
  ...
}:
with lib;

let
  cfg = config.modules.basic-gui;
in
{
  options.modules.basic-gui = {
    enable = mkEnableOption "Basic-GUI specialisation: efficient desktop, 50% CPU clamp, single monitor, agents on-demand";

    # When true, also disable networking services (NetworkManager, tailscale, warp)
    # Default: false - keep networking for remote access
    disableNetworking = mkOption {
      type = types.bool;
      default = false;
      description = "Also disable NetworkManager, tailscale, and cloudflare-warp in basic-gui";
    };

    # Additional services to keep off at boot (manual-start, never masked)
    extraDisabledServices = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Additional systemd service names to detach from boot targets in basic-gui (units stay installed and manually startable)";
    };

    # User services to keep off at boot (manual-start, never masked)
    extraDisabledUserServices = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Additional systemd user service names to detach from boot targets in basic-gui (units stay installed and manually startable)";
    };
  };

  config = mkIf cfg.enable {
    # ── Specialisation definition ──
    # Activated by: power-tier-switch basic-gui
    # Restore auto-switching: power-tier-switch auto
    specialisation.basic-gui.configuration = {
      # ═══ CPU CLAMP ═══
      # 50% max perf on BAT, boost off, HWP dyn boost off, EPP power, low-power platform profile
      # CPU values live inline here (basic-gui is its own tier, distinct from ttyPerfTiers which is
      # tty-specific: base=100, basic-gui=50, tty=30, ultra-tty=5).
      services.tlp.settings = {
        CPU_MAX_PERF_ON_BAT = lib.mkForce 50;
        CPU_BOOST_ON_BAT = lib.mkForce 0;
        CPU_HWP_DYN_BOOST_ON_BAT = lib.mkForce 0;
        CPU_ENERGY_PERF_POLICY_ON_BAT = lib.mkForce "power";
        PLATFORM_PROFILE_ON_BAT = lib.mkForce "low-power";
      };

      # ═══ AGENT HARNESSES — ON-DEMAND (INSTALLED, OFF AT BOOT) ═══
      # Units stay installed but are detached from boot targets; start by hand:
      #   sudo systemctl start cloudflare-warp ip-warp-rotator ip-rotator-proxy
      #   systemctl --user start herdr
      # Deliberately NOT `enable = false`: NixOS renders that as an EMPTY unit
      # file, which systemd reports as `masked`, so `systemctl start` refuses.
      # `wantedBy = [ ]` keeps the unit startable while starting nothing.
      # herdr is a USER unit; opencode-web is Home-Manager-managed.
      systemd.services.ip-rotator-proxy.wantedBy = lib.mkForce [ ];
      systemd.services.ip-warp-rotator.wantedBy = lib.mkForce [ ];
      systemd.services.cloudflare-warp.wantedBy = lib.mkForce [ ];
      systemd.user.services.herdr.wantedBy = lib.mkForce [ ];

      # ═══ COMPOSITOR — EFFICIENT DESKTOP (niri stays ON) ═══
      # basic-gui keeps niri running with the basic-gui display tier:
      # single eDP-1, HDMI-A-1 off, animations off, blur passes 0,
      # swaybg still wallpaper only, wluma conservative, reduced transparency.
      # The niri config itself (outputs, blur, animations, wallpaper,
      # transparency) is Home-Manager-managed and cannot be changed from a
      # system specialisation. The display-tier spec lives in
      # config.modules.power.displayTiers.basic-gui (modules/nixos/power.nix)
      # and is applied to the niri config in home-manager/niri.nix.
      # niri stays startable by hand: `systemctl --user start niri`.

      # ═══ BLUETOOTH OFF ═══
      # power.nix sets powerOnBoot=false with mkForce; reinforce here
      hardware.bluetooth.powerOnBoot = lib.mkForce false;

      # ═══ USB AUTOSUSPEND — AGGRESSIVE ═══
      # All USB autosuspend on (denylist in power.nix protects critical devices)
      services.tlp.settings.USB_AUTOSUSPEND = lib.mkForce 1;

      # ═══ RADIOS — WIFI ONLY ═══
      # Keep wifi for remote access; disable bluetooth, wwan
      services.tlp.settings.DEVICES_TO_DISABLE_ON_STARTUP = lib.mkForce "bluetooth wwan";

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
    environment.etc."basic-gui-help.txt" = {
      text = ''
        ═══════════════════════════════════════════════════════════
        BASIC-GUI MODE — Efficient Desktop (50% CPU, Single Monitor)
        ═══════════════════════════════════════════════════════════

        ACTIVATION
          power-tier-switch basic-gui    # Enter the basic-gui specialisation (50% CPU clamp, efficient desktop)
          power-tier-switch auto         # Restore automatic AC/BAT switching

        ON-DEMAND SERVICES (installed, off at boot — start manually when needed)
          # System services (need sudo; start warp first, proxy last):
          sudo systemctl start cloudflare-warp     # WARP tunnel (SOCKS5 :40000)
          sudo systemctl start ip-warp-rotator     # WARP rotation loop (:8001 status)
          sudo systemctl start ip-rotator-proxy    # Opencode proxy with rotating WARP

          # User services (no sudo):
          systemctl --user start herdr             # Herdr agent dashboard
          systemctl --user start niri              # Graphical compositor (stays on in basic-gui)

        STOPPING WHAT THE MODE CANNOT DETACH
          systemctl --user stop opencode-web       # HM-managed daemon, stop by hand

        DEEPER / SHALLOWER
          power-tier-switch ultra-tty    # Extreme battery (5% CPU, TUI only)
          power-tier-switch adv-tty      # Minimal GUI (30% CPU clamp)
          power-tier-switch full-beautiful  # Full performance (100% CPU, dual monitor)

        TIER CYCLE
          power-tier-switch cycle      # ultra-tty → adv-tty → basic-gui → full-beautiful

        STATUS
          power-tier-switch status     # Show current tier + TLP mode

        DISPLAY TIER (basic-gui spec — modules/nixos/power.nix)
          • Single eDP-1 1920x1080@59.977, HDMI-A-1 off
          • Animations off, blur passes 0
          • swaybg still wallpaper only (no mpvpaper/awww video)
          • wluma conservative, stylix transparency reduced
          • `niri msg output HDMI-A-1 disable` applied automatically by
            `power-tier-switch basic-gui` (runtime, guarded if niri is down)
          • Config-level changes (blur/animations/wallpaper/transparency)
            live in home-manager/niri.nix — edit there for persistent changes

        NOTES
        • TLP enters MANUAL mode after power-tier-switch basic-gui/full-beautiful
        • Run 'power-tier-switch auto' to restore automatic AC/BAT switching
        • Critical USB devices protected by denylist (YubiKey, RTL8812AU wifi, fingerprint)
        • Bluetooth off at boot; run 'bluetoothctl power on' to enable
        • Wifi stays on for remote access; disable with 'nmcli radio wifi off' if needed

        ═══════════════════════════════════════════════════════════
      '';
      mode = "0644";
    };
  };
}
