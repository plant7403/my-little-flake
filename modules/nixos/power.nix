{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.modules.power;
in
{
  # Single location for ALL TLP/power settings (battery-profiles todo 2).
  # Later todos extend THIS file only — never scatter power knobs across
  # hosts/stellar/configuration.nix again.
  options.modules.power = {
    enable = mkEnableOption "TLP single-backend laptop power policy (most-advanced baseline)";

    # ── Per-tier display/compositor spec (todo 9; consumed by todo 11) ──
    # Pure data, no system side effects: specialisations read
    # config.modules.power.displayTiers.<tier> and apply the matching niri /
    # wallpaper / wluma / stylix deltas. Base system keeps today's full
    # layout; low-tier values apply only inside the basic-gui spec.
    displayTiers = mkOption {
      type = types.attrsOf (types.attrsOf types.anything);
      default = {
        # basic-gui: single internal panel, still
        # wallpaper via swaybg only. NEVER enable mpvpaper+awww together
        # here — video daemons are base-only.
        basic-gui = {
          outputs = {
            "eDP-1" = {
              enable = true;
              # EXACT live mode string (niri msg outputs 2026-09-12):
              # "1920x1080 @ 59.977 Hz (preferred)". NixOS niri module
              # takes mode as { width, height, refresh } — use 1920/1080/
              # 59.977 verbatim, never a rounded 60.
              mode = {
                width = 1920;
                height = 1080;
                refresh = 59.977;
              };
              variable-refresh-rate = false;
              backdrop-color = "#000000";
              position = {
                x = 0;
                y = 0;
              };
            };
            "HDMI-A-1" = {
              enable = false;
            };
          };
          animations = false;
          blurPasses = 0;
          wallpaper = "swaybg-still";
          videoWallpaper = false;
          wluma = "conservative";
          stylixTransparency = "reduced";
        };
      };
      description = "Display/compositor savings spec for the basic-gui battery-profile specialisation.";
    };

    # ── Per-tier TTY perf spec (todo 10; consumed by the tty spec) ──
    # Machine-readable copy of the todo-3 tier table for the console
    # tier. The specialisation reads config.modules.power.ttyPerfTiers.<tier>
    # so the 30 cap lives in exactly one place (never global — a 30%
    # global cap would make GUI tiers unusable, see CPU section below).
    ttyPerfTiers = mkOption {
      type = types.attrsOf (types.attrsOf types.anything);
      default = {
        tty = {
          cpuMaxPerfOnBat = 30;
          hwpDynBoostOnBat = 0;
          soundPowerSaveOnAc = 1;
        };
      };
      description = "CPU/audio caps for the tty specialisation.";
    };

    # ── Per-tier ultra-TTY spec (extreme battery; consumed by the ultra-tty
    # specialisation in hosts/stellar/configuration.nix) ──
    ultraPerfTiers = mkOption {
      type = types.attrsOf (types.attrsOf types.anything);
      default = {
        ultra-tty = {
          cpuMaxPerfOnBat = 5;
          hwpDynBoostOnBat = 0;
          soundPowerSaveOnAc = 1;
        };
      };
      description = "CPU/audio caps for the ultra-tty specialisation (extreme battery).";
    };
  };

  config = mkIf cfg.enable {
    # ── Single power backend: TLP. PPD + auto-cpufreq must stay off ──
    # Baseline (task 1) surprise: power-profiles-daemon.service was RUNNING
    # with profile balanced. TLP + PPD together eval-fails (nixpkgs
    # assertion), so PPD is explicitly disabled here, not merely left
    # at its default.
    services.tlp.enable = true;
    services.power-profiles-daemon.enable = false;
    services.auto-cpufreq.enable = false;

    # ── powertop: meter only, never auto-tune ──
    # TLP already applies the `powertop --auto-tune` policy set (linrunner
    # FAQ: "TLP will take care of the majority of settings that powertop
    # --autotune would"); auto-tune at boot would fight TLP. Keep the
    # binary installed for measurement (`powertop --html`, tunables tab).
    powerManagement = {
      enable = true;
      powertop.enable = false;
      # TLP owns SATA link power via SATA_LINKPWR_* (todo 4); the NixOS
      # blanket knob must stay null or the tlp module assertion fires.
      scsiLinkPolicy = null;
      # Powersave base governor; TLP overrides per power source below.
      cpuFreqGovernor = mkDefault "powersave";
    };
    environment.systemPackages = with pkgs; [ powertop ];

    # thermald stays ON: Intel i7-1065G7 needs thermald + TLP composed
    # (todo 3). Migrated here from hosts/stellar/configuration.nix:239
    # per the single-location rule.
    services.thermald.enable = true;

    # ── Bluetooth off at boot (todo 6 owns the radio default) ──
    # system.nix sets powerOnBoot=false when desktop=true; the power policy
    # agrees, so plain false here suffices. mkForce was removed because it
    # leaks into every specialisation (incl. full-beautiful) and conflicts
    # with a specialisation's own mkForce override. Individual specialisations
    # (e.g. full-beautiful) can still override with mkForce within their own
    # scope. Manual `bluetoothctl power on` still works anytime after boot.
    hardware.bluetooth.powerOnBoot = false;

    services.tlp.settings = {
      # ── Operation ──
      TLP_ENABLE = 1;
      # AC default avoids hot-on-AC misclassification; udev flips to BAT
      # within ~10s of unplug (todo 7 owns the switch + resume hooks).
      # Legacy name kept per review repair — TLP >= 1.10 still maps it to
      # TLP_PROFILE_DEFAULT.
      TLP_DEFAULT_MODE = "AC";
      TLP_AUTO_SWITCH = 1;
      TLP_PERSISTENT_DEFAULT = 0;

      # ── CPU governor + EPP (todo 3 verifies via `tlp-stat -p`) ──
      CPU_SCALING_GOVERNOR_ON_AC = "performance";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
      CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
      # Base (default boot) = max CPU power on BAT too; saving tiers mkForce their own.
      CPU_ENERGY_PERF_POLICY_ON_BAT = "performance";

      # ── Per-tier BAT perf-cap hooks (values consumed by todos 10-11) ──
      # Tier table — specialisations override CPU_MAX_PERF_ON_BAT:
      #   base=full=100, basic-gui=50, tty=30
      # Base default 100 = full perf: the desktop stays fully usable on
      # BAT. Tighter caps live in the tty specialisation only (todo 10).
      # Machine-readable copy: options.modules.power.ttyPerfTiers above —
      # specs consume it, never duplicate the numbers.
      CPU_MIN_PERF_ON_AC = 0;
      CPU_MAX_PERF_ON_AC = 100;
      CPU_MIN_PERF_ON_BAT = 0;
      CPU_MAX_PERF_ON_BAT = 100;

      # ── Boost ──
      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 1;
      # HWP dynamic boost stays ON for BAT here; the tty spec forces it to 0
      # (todo 10). Turning it off on GUI tiers triple-stacks
      # powersave+EPP-power+no-boost into a latency cliff on this chip.
      CPU_HWP_DYN_BOOST_ON_AC = 1;
      CPU_HWP_DYN_BOOST_ON_BAT = mkDefault 1;

      # ── Platform profile ──
      PLATFORM_PROFILE_ON_AC = "performance";
      PLATFORM_PROFILE_ON_BAT = "performance";

      # ── Charge thresholds 40-80 (todo 6 verify-first: UNSUPPORTED) ──
      # Verified 2026-09-12: `ls /sys/class/power_supply/BAT0/charge_control_*`
      # → "No existe el fichero o el directorio"; BAT0 (Celxpert L19C3PD6,
      # 619 cycles) exposes no charge-control nodes, and `sudo -n tlp-stat -b`
      # is password-gated (privileged readout deferred to todos 7/12).
      # Verdict: UNSUPPORTED — these keys are a harmless no-op kept so a
      # future battery/EC picks them up with no config change. Do NOT claim
      # thresholds active. Manual one-shots (need root, documented here):
      # `tlp setcharge 40 80 BAT0`, `tlp fullcharge [BAT0]`, `tlp chargeonce [BAT0]`.
      START_CHARGE_THRESH_BAT0 = 40;
      STOP_CHARGE_THRESH_BAT0 = 80;
      RESTORE_THRESHOLDS_ON_BAT = 1;

      # ── PCIe/ASPM + runtime PM + SATA + audio (todo 4) ──
      # Runtime PM: devices autosuspend on BAT, stay on on AC.
      RUNTIME_PM_ON_AC = "on";
      RUNTIME_PM_ON_BAT = "auto";
      # ASPM test-then-revert: powersupersave tried first; after unplug +
      # BAT soak check `dmesg | grep -i aer` — must stay clean (empty).
      # Any AER error line → fall back to "powersave" and record in
      # .omo/evidence/battery-profiles/task-4-aspm.md. Pre-change AER: clean.
      # (/sys/module/pcie_aspm/parameters/policy offers
      # performance/powersave/powersupersave, so the value is supported.)
      PCIE_ASPM_ON_AC = "performance";
      PCIE_ASPM_ON_BAT = "powersupersave";
      # SATA: NO-OP on this host — NVMe-only (disk-config.nix: /dev/nvme0n1,
      # no /dev/sd*, no /sys/class/ata_port, /sys/block = dm/nvme/zram only).
      # Keys kept explicit so the setting is deliberate, not forgotten; with
      # no SATA disks TLP skips them. Do NOT force DISK_IOSCHED, and leave
      # powerManagement.scsiLinkPolicy = null (TLP owns SATA — assertion).
      # AHCI_RUNTIME_PM_* intentionally unset (no AHCI ports in use).
      SATA_LINKPWR_ON_AC = "med_power_with_dipm";
      SATA_LINKPWR_ON_BAT = "med_power_with_dipm";
      DISK_APM_LEVEL_ON_AC = "254";
      DISK_APM_LEVEL_ON_BAT = "128";
      # DISK_IOSCHED deliberately unset: no rotational media present (bfq
      # only helps spinning rust; NVMe uses none/mq-deadline). Revisit only
      # if a rotational /dev/sd* ever appears.
      # Audio codec powersave on BAT. sound.nix suspend-timeout=0 stays
      # untouched (crackling-fix quantum-1024 history): if crackle appears,
      # override per-tier (audio tier sets SOUND_POWER_SAVE_ON_BAT=0) instead
      # of touching sound.nix — preventive exclude beats revert-after-crackle.
      SOUND_POWER_SAVE_ON_AC = 0;
      SOUND_POWER_SAVE_ON_BAT = 1;
      SOUND_POWER_SAVE_CONTROLLER = "Y";

      # ── USB autosuspend (todo 5) ──
      # Autosuspend ON for power saving; denylist protects devices that
      # must never suspend. The RTL8812AU udev rule in
      # modules/nixos/system/hardware.nix:174-178 stays as the second
      # layer (belt + suspenders) — do NOT remove it.
      # Denylist contents (verified 2026-09-12):
      #   0bda:8812 — Realtek RTL8812AU wifi uplink (rtw88_8812au loaded;
      #     device unplugged at discovery time, kept: known -71 reset
      #     issues per bhy — must never autosuspend).
      #   1050:0407 — YubiKey OTP+FIDO+CCID (exact ID from repo ground
      #     truth: hardware.nix:148-149 usbguard rules + yubikey.nix:78
      #     PRODUCT=="1050/407/543"; unplugged at discovery, kept).
      #   06cb:00be — Synaptics fingerprint reader (live on lsusb Bus 003).
      # Input devices: NONE on USB (internal kbd = i8042 AT Set 2,
      # touchpad = I2C SYNA2BA6 06CB:CE2D, buttons = platform) — nothing
      # to add; usbhid inputs are excluded by TLP default anyway.
      # Audio + BT excluded globally (camera uvcvideo 174f:243f keeps
      # autosuspend; BT 8087:0aaa covered by the btusb exclude).
      # Verified against linrunner.de/tlp/settings/usb.html (TLP 1.10.2).
      USB_AUTOSUSPEND = 1;
      # Nix list form: the tlp module only quotes lists (mkTlpConfig in
      # nixpkgs tlp.nix), rendering USB_DENYLIST="0bda:8812 ..." exactly
      # as linrunner docs show. A plain space-separated string would
      # render UNQUOTED and TLP would misparse it.
      USB_DENYLIST = [
        "0bda:8812"
        "1050:0407"
        "06cb:00be"
      ];
      USB_EXCLUDE_AUDIO = 1;
      USB_EXCLUDE_BTUSB = 1;

      # ── Radios + wifi powersave (todo 6) ──
      # Single wifi-powersave source of truth = NetworkManager
      # (networking.networkmanager.wifi.powersave=true in
      # modules/nixos/system/system.nix, next to wifi.macAddress — the NixOS
      # option writes a per-connection default, NOT the broken [device-*]
      # key). TLP wifi control is explicitly OFF below so the two never
      # stack, and the iwlwifi modprobe power_save line stays commented:
      # NM xor TLP xor modprobe, never more than one. rtw88-only fallback
      # rejected as unimplementable — TLP has no per-driver wifi toggle,
      # only global on/off (installed tlp 1.10.2 defaults.conf confirms
      # WIFI_PWR_ON_AC=off / WIFI_PWR_ON_BAT=on, so "off" here is a real
      # override, not a restatement of defaults).
      WIFI_PWR_ON_AC = "off";
      WIFI_PWR_ON_BAT = "off";
      # Radios off at boot EXCEPT wifi: the RTL8812AU USB stick on
      # rtw88_8812au is the wifi uplink — never disable wifi, never
      # autosuspend it (todo 5 denylists 0bda:8812 on USB). WOL off.
      DEVICES_TO_DISABLE_ON_STARTUP = "bluetooth wwan";
      WOL_DISABLE = "Y";
    };

    # ── Display + compositor cost deltas per tier (todo 9) ──
    # Savings hierarchy (honest framing, Intel i7-1065G7 iGPU):
    #   HDMI-off > 60Hz cap > video-wallpaper-off > blur/animations-off.
    # VRR-off saves ~0W on this Intel iGPU — do NOT claim VRR as a major
    # saver. PSR is already dead (i915 enable_psr=0 in hardware), so no
    # panel-self-refresh savings exist to claim either.
    # Base behaviour is UNCHANGED here — today's niri
    # outputs in home-manager/niri.nix stay as-is. The low-tier delta applies
    # only inside the todo-11 basic-gui specialisation, which reads
    # config.modules.power.displayTiers above:
    #   basic-gui → single eDP-1 1920x1080@59.977 (exact live
    #     string), VRR off, HDMI-A-1 off, backdrop #000000, animations off,
    #     blur passes 0, swaybg still image only (mpvpaper + awww daemons
    #     both OFF — never run them together on low tiers), wluma
    #     conservative, stylix transparency reduced.
    #   base = full: current dual layout (eDP-1 0,840 + HDMI-A-1
    #     portrait 1920,0, VRR on), blur passes 3, animations on, video
    #     wallpaper (mpvpaper xor awww — one video source, never both with
    #     swaybg fighting underneath; see modules/nixos/awww.nix NOTE),
    #     wluma full, stylix transparency full (lives in base config +
    #     home-manager/niri.nix, no spec needed).
    # (Todo 7 owns the AUTO-SWITCH section — do not add resume/udev hooks
    # in this block; concurrent edit.)

    # ── Kernel module powersave (todo 4; `options` prefix is mandatory) ──
    # snd_hda_intel codec power_save is safe alongside sound.nix (which only
    # pins the PipeWire suspend-timeout, a different layer; module is loaded
    # with power_save=1 kernel default already). iwlwifi line staged
    # COMMENTED: todo 6 owns the single wifi-powersave source of truth
    # (NM vs TLP WIFI_PWR vs modprobe) — do not stack all three here.
    boot.extraModprobeConfig = ''
      options snd_hda_intel power_save=1
      # options iwlwifi power_save=1  # todo 6 decides; NM/TLP/modprobe pick one
    '';

    # ── Tier-helper passwordless tlp (todo 8 flag) ──
    # power-tier-switch (pkgs/power-tier-switch.nix) shells out to
    # `tlp bat|ac|start`, which needs root. This rule lets wheel run the tlp
    # binary passwordless for interactive keybind use. Path form is
    # /run/current-system/sw/bin/tlp (NOT /nix/store/…-tlp-…/bin/tlp) so the
    # rule survives rebuilds. Base `execWheelOnly = true` + passless TPM
    # backend are untouched (agent-side constraints live there, not here).
    security.sudo.extraRules = [
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "/run/current-system/sw/bin/tlp";
            options = [ "NOPASSWD" ];
          }
        ];
      }
      # ── Tier-helper specialisation switches (todo 8) ──
      # power-tier-switch (pkgs/power-tier-switch.nix) enters a tier by running
      # switch-to-configuration from inside that specialisation's own /run tree
      # and leaves it by re-activating the parent configuration. A
      # specialisation has no systemd target, so these two paths are the ONLY
      # supported entry/exit points (see
      # nixos/modules/system/activation/specialisation.nix).
      #
      # Each rule is scoped to an exact absolute path (so it survives rebuilds
      # — /nix/store/…-nixos-system-… would not) AND to the exact action
      # argument: switch-to-configuration is a shell script, and sudo refuses to
      # pass arguments to a script unless the sudoers entry spells them out, so
      # the bare path would run with no action and only print usage. No bare
      # switch-to-configuration/systemctl/ALL grant.
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "/run/current-system/specialisation/ultra-tty/bin/switch-to-configuration test";
            options = [ "NOPASSWD" ];
          }
        ];
      }
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "/run/current-system/specialisation/adv-tty/bin/switch-to-configuration test";
            options = [ "NOPASSWD" ];
          }
        ];
      }
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "/run/current-system/specialisation/basic-gui/bin/switch-to-configuration test";
            options = [ "NOPASSWD" ];
          }
        ];
      }
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "/run/current-system/specialisation/full-beautiful/bin/switch-to-configuration test";
            options = [ "NOPASSWD" ];
          }
        ];
      }
      {
        groups = [ "wheel" ];
        commands = [
          {
            command = "/run/current-system/bin/switch-to-configuration switch";
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];
  };
}
