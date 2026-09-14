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

    # ── Per-tier display/compositor spec (todo 9; consumed by todos 10-11) ──
    # Pure data, no system side effects: specialisations read
    # config.modules.power.displayTiers.<tier> and apply the matching niri /
    # wallpaper / wluma / stylix deltas. Base system keeps today's full
    # layout; low-tier values apply only inside basic-gui/tty specs.
    displayTiers = mkOption {
      type = types.attrsOf (types.attrsOf types.anything);
      default = {
        # Low tiers (basic-gui and below): single internal panel, still
        # wallpaper via swaybg only. NEVER enable mpvpaper+awww together
        # here — video daemons are full-beautiful-only.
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
        # Top tier: today's live-verified layout (working-tree ground truth
        # 2026-09-12: eDP-1 at 0,840 + HDMI-A-1 portrait at 1920,0 with
        # shared cursor edge). VRR stays on eDP-1 here.
        full-beautiful = {
          outputs = {
            "eDP-1" = {
              enable = true;
              mode = {
                width = 1920;
                height = 1080;
                refresh = 59.977;
              };
              variable-refresh-rate = true;
              position = {
                x = 0;
                y = 840;
              };
            };
            "HDMI-A-1" = {
              enable = true;
              mode = {
                width = 1920;
                height = 1080;
                refresh = 60.0;
              };
              variable-refresh-rate = true;
              rotation = 90;
              position = {
                x = 1920;
                y = 0;
              };
            };
          };
          animations = true;
          blurPasses = 3;
          wallpaper = "mpvpaper-or-awww-video";
          videoWallpaper = true;
          wluma = "full";
          stylixTransparency = "full";
        };
      };
      description = "Per-tier display/compositor savings spec for battery-profile specialisations.";
    };

    # ── Per-tier TTY perf spec (todo 10; consumed by ultra-tty/adv-tty) ──
    # Machine-readable copy of the todo-3 tier table for the two console
    # tiers. Specialisations read config.modules.power.ttyPerfTiers.<tier>
    # so the 30/40 caps live in exactly one place (never global — a 30%
    # global cap would make GUI tiers unusable, see CPU section below).
    ttyPerfTiers = mkOption {
      type = types.attrsOf (types.attrsOf types.anything);
      default = {
        ultra-tty = {
          cpuMaxPerfOnBat = 30;
          hwpDynBoostOnBat = 0;
          soundPowerSaveOnAc = 1;
        };
        adv-tty = {
          cpuMaxPerfOnBat = 40;
          hwpDynBoostOnBat = 1;
          soundPowerSaveOnAc = 0;
        };
      };
      description = "Per-tier CPU/audio caps for the tty specialisations.";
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
    # system.nix enables BT with powerOnBoot=true; the power policy owns
    # the boot default here, so mkForce wins without touching system.nix.
    # Manual `bluetoothctl power on` still works anytime after boot.
    hardware.bluetooth.powerOnBoot = mkForce false;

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
      CPU_ENERGY_PERF_POLICY_ON_BAT = "power";

      # ── Per-tier BAT perf-cap hooks (values consumed by todos 10-11) ──
      # Tier table — specialisations override CPU_MAX_PERF_ON_BAT:
      #   ultra-tty = 30, adv-tty = 40, basic-gui = 50-60, full = 100
      # Base default 60 = top of the basic-gui range: the desktop stays
      # usable on BAT. A global 30% cap would make GUI tiers unusable,
      # so tighter caps live in the tty specialisations only (todo 10).
      # Machine-readable copy: options.modules.power.ttyPerfTiers above —
      # specs consume it, never duplicate the numbers.
      CPU_MIN_PERF_ON_AC = 0;
      CPU_MAX_PERF_ON_AC = 100;
      CPU_MIN_PERF_ON_BAT = 0;
      CPU_MAX_PERF_ON_BAT = 60;

      # ── Boost ──
      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 0;
      # HWP dynamic boost stays ON for BAT here; ultra-tty forces it to 0
      # (todo 10). Turning it off on GUI tiers triple-stacks
      # powersave+EPP-power+no-boost into a latency cliff on this chip.
      CPU_HWP_DYN_BOOST_ON_AC = 1;
      CPU_HWP_DYN_BOOST_ON_BAT = 1;

      # ── Platform profile ──
      PLATFORM_PROFILE_ON_AC = "performance";
      PLATFORM_PROFILE_ON_BAT = "low-power";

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
    # Base (full-beautiful) behaviour is UNCHANGED here — today's niri
    # outputs in home-manager/niri.nix stay as-is. Low-tier deltas apply
    # only inside the todos 10-11 specialisations, which read
    # config.modules.power.displayTiers above:
    #   basic-gui and below → single eDP-1 1920x1080@59.977 (exact live
    #     string), VRR off, HDMI-A-1 off, backdrop #000000, animations off,
    #     blur passes 0, swaybg still image only (mpvpaper + awww daemons
    #     both OFF — never run them together on low tiers), wluma
    #     conservative, stylix transparency reduced.
    #   full-beautiful → current dual layout (eDP-1 0,840 + HDMI-A-1
    #     portrait 1920,0, VRR on), blur passes 3, animations on, video
    #     wallpaper (mpvpaper xor awww — one video source, never both with
    #     swaybg fighting underneath; see modules/nixos/awww.nix NOTE),
    #     wluma full, stylix transparency full.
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

    # ── TODO 7 BLOCK START: auto AC/BAT switching + resume hooks ──
    # (todo 9 display lane: do not edit inside these markers)
    # TLP_AUTO_SWITCH=1 + TLP_DEFAULT_MODE=AC live in services.tlp.settings
    # above (Operation section). Rationale recap: AC default avoids a
    # hot-on-AC misclassification at boot; TLP's udev rule flips to BAT
    # within ~10s of unplug. If live QA ever observes hot-on-AC, flip
    # DEFAULT_MODE to BAT and record in
    # .omo/evidence/battery-profiles/task-7-auto.md.
    #
    # Resume-hook wiring mirrors the nixpkgs-canonical replacement for the
    # removed powerManagement.resumeCommands (see
    # nixos/modules/config/power-management.nix `sleep-actions`: WantedBy
    # sleep.target, Before sleep.target, StopWhenUnneeded,
    # RemainAfterExit, real work in preStop which runs when sleep.target
    # stops post-resume). The pre-sleep script below only saves backlight.
    # suspend-then-hibernate target is wired although this host configures
    # no HibernateDelay (no systemd.sleep.settings today) so the hook also
    # fires if that mode is ever enabled.
    #
    # `tlp start` (NOT `tlp bat|ac`): bat|ac forces MANUAL mode and ignores
    # later power-source changes until reboot/`tlp start` (tlp(8), todo 2
    # learning) — calling it on every resume would silently kill
    # auto-switch. `tlp start` re-applies the profile for the CURRENT power
    # source and leaves auto-switch armed.
    #
    # Brightness: pre-sleep `brightnessctl --save`, post-resume
    # `brightnessctl --restore` (root; covers intel_backlight +
    # kbd_backlight devices owned by the niri brightness keys in
    # home-manager/niri.nix:329-335). Adaptive dimming stays owned by the
    # user-session wluma service (home-manager/stellar.nix); the kernel
    # normally preserves backlight across suspend, so this is
    # belt-and-suspenders. Both calls are guarded (`|| true`) — restore
    # must never fail the unit (e.g. no save file exists after a reboot).
    #
    # post-resume.target: CHECKED 2026-09-12 —
    # `systemctl cat post-resume.target` → "No files found for
    # post-resume.target" (exit 1). Only sleep.target/suspend.target/
    # hibernate.target/suspend-then-hibernate.target exist. NOT referenced.
    systemd.services.tlp-auto-resume = {
      description = "Re-apply TLP power-source mode + backlight after resume (battery-profiles todo 7)";
      wantedBy = [
        "suspend.target"
        "hibernate.target"
        "suspend-then-hibernate.target"
        "sleep.target"
      ];
      before = [ "sleep.target" ];
      unitConfig.StopWhenUnneeded = true;
      script = ''
        ${pkgs.brightnessctl}/bin/brightnessctl --save || true
      '';
      preStop = ''
        # Post-resume (sleep.target stopping): re-arm auto-switch for the
        # current power source, then restore pre-sleep backlight.
        ${pkgs.tlp}/bin/tlp start || true
        ${pkgs.brightnessctl}/bin/brightnessctl --restore || true
      '';
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
    };
    # ── TODO 7 BLOCK END ──

    # ── TODO 10 BLOCK START: ultra-tty + adv-tty specialisations ──
    # TTY tiers ignore displayTiers (no GUI to arrange): no niri outputs, no
    # wallpaper daemons, no wluma/style deltas. TTY = lowest clocks + radios
    # off + no graphical.target pull (verified via build closures + boot
    # entries, NOT live switch — rebooted-boot QA deferred to todo 12).
    # systemd.defaultUnit is a verified nixpkgs option (default
    # "multi-user.target"; live default.target = graphical.target, checked
    # 2026-09-12) — mkForce pins the console boot explicitly.
    # Perf numbers are NOT hardcoded here: both specs consume
    # config.modules.power.ttyPerfTiers (single source, todo-3 table).
    # Lid ownership: base logind ignores the lid in ALL power states
    # (hosts/stellar/configuration.nix logind block: HandleLidSwitch,
    # ExternalPower, Docked = ignore + IdleAction = ignore) because niri
    # owns lock-only on lid-close (home-manager/niri.nix switch-events).
    # With no compositor in this spec there is no screen locker, so lid-close
    # here is plain ignore (no suspend anywhere per owner NEVER rule
    # 2026-09-14) — tty keeps no suspend, documented, not silent.
    #
    # TAILSCALE VERDICT (remote-access safety, checked 2026-09-12): KEEP ON
    # in BOTH tiers + document, never disable. Rationale: services.tailscale
    # carries --login-server https://head.pak.academy (tailscale.nix:42) and
    # openssh listens on port 3370 (system.nix:380) — off-LAN access exists
    # ONLY via the tailnet. LAN SSH would need NM up plus a known LAN IP and
    # offers no proven fallback, so killing tailscale in ultra-tty would
    # strand off-LAN remote access. No `services.tailscale.enable = false`
    # anywhere below — deliberate, not forgotten.
    # Wifi is NOT disabled either: the RTL8812AU USB stick (0bda:8812) on
    # rtw88_8812au is the wifi uplink (todos 5/6) — DEVICES_TO_DISABLE_ON_
    # STARTUP stays "bluetooth wwan" exactly as todo 6 set it. NetworkManager
    # + openssh stay at base values (NM on, sshd :3370) in both tiers so LAN
    # and tailnet fallbacks remain. sops-nix + impermanence persists are
    # untouched (login must work); modules.power.enable chain intact.
    specialisation."ultra-tty".configuration = {
      # Boot to console even if a display-manager unit lingers in the base.
      systemd.defaultUnit = mkForce "multi-user.target";
      # No compositor, no shell widgets, no greeter.
      programs.niri.enable = mkForce false;
      programs.noctalia.enable = mkForce false;
      programs.noctalia-greeter.enable = mkForce false;
      # Radios: full BT module off (stronger than todo 6 powerOnBoot=false,
      # which only powers BT down at boot but leaves the stack loaded).
      hardware.bluetooth.enable = mkForce false;
      services.tlp.settings = {
        # Ultra caps from options.modules.power.ttyPerfTiers (todo-3 table:
        # 30 + no HWP dynamic boost, ultra-tty-only, never global).
        CPU_MAX_PERF_ON_BAT = mkForce cfg.ttyPerfTiers."ultra-tty".cpuMaxPerfOnBat;
        CPU_HWP_DYN_BOOST_ON_BAT = mkForce cfg.ttyPerfTiers."ultra-tty".hwpDynBoostOnBat;
        # Aggressive audio powersave: BAT already 1 at base, so ultra also
        # forces AC to 1 (no compositor audio session to protect; the
        # sound.nix suspend-timeout=0 crackling guard stays untouched).
        SOUND_POWER_SAVE_ON_AC = mkForce cfg.ttyPerfTiers."ultra-tty".soundPowerSaveOnAc;
        SOUND_POWER_SAVE_ON_BAT = mkForce 1;
      };
      # No niri in this tier → logind owns the lid: ignore on close in all
      # power states (owner NEVER-suspend rule 2026-09-14; no locker exists
      # on a console, so lock-only degrades to ignore here). Docked inherits
      # the base ignore (no override needed — same value merges clean).
      services.logind.settings.Login = {
        HandleLidSwitch = mkForce "ignore";
        HandleLidSwitchExternalPower = mkForce "ignore";
      };
    };
    specialisation."adv-tty".configuration = {
      systemd.defaultUnit = mkForce "multi-user.target";
      programs.niri.enable = mkForce false;
      programs.noctalia.enable = mkForce false;
      programs.noctalia-greeter.enable = mkForce false;
      hardware.bluetooth.enable = mkForce false;
      # Remote-access safe by construction: NetworkManager + openssh (:3370)
      # + tailscale (head.pak.academy) all stay at base values.
      services.tlp.settings = {
        # Adv cap from options.modules.power.ttyPerfTiers (40); HWP dynamic
        # boost stays at base 1 (todo 3: no latency cliff outside ultra-tty).
        CPU_MAX_PERF_ON_BAT = mkForce cfg.ttyPerfTiers."adv-tty".cpuMaxPerfOnBat;
      };
      # No niri in this tier → logind owns the lid again (suspend on close).
      services.logind.settings.Login = {
        HandleLidSwitch = mkForce "suspend";
        HandleLidSwitchExternalPower = mkForce "suspend";
      };
      # SSH explicitly retained (base: modules.system.ssh = true, :3370).
      # Restated plain-true so the guarantee is grep-able; same value as
      # base, no conflict.
      services.openssh.enable = true;
      # Console admin CLI layer (NM daemon + nmcli/nmtui come from base
      # networking.networkmanager.enable in system.nix).
      environment.systemPackages = with pkgs; [
        networkmanager
        wirelesstools
      ];
    };
    # ── TODO 10 BLOCK END ──

    # ── TODO 11 BLOCK START: basic-gui + full-beautiful specialisations ──
    # GUI tiers share ONE data source: config.modules.power.displayTiers
    # (todo 9, options block above). Every display/compositor value below is
    # read off cfg.displayTiers.<tier> — no duplicated mode strings, no
    # second display-logic location. Balanced merged into full per user
    # decision (plan TL;DR + todo 11): there is NO separate balanced spec.
    # PPD is NOT reintroduced anywhere: both specs restate
    # services.power-profiles-daemon.enable = false (same value as base, a
    # grep-able proof the TLP-single-backend rule holds per tier).
    # HM targeting: niri outputs/blur/animations live in the home-manager
    # niri module (inputs.niri.homeModules.niri, sharedModules in
    # modules/nixos/system/frameworks.nix:186-189; ground truth
    # home-manager/niri.nix, NEVER edited here). Specialisation configuration
    # merges as a NixOS module, so it reaches them via
    # home-manager.users.inti.programs.niri.settings — only keys already
    # present in the working tree are overridden below (enable,
    # variable-refresh-rate, backdrop-color, position, transform.rotation,
    # blur.passes, animations.slowdown). The tier `mode = { width, height,
    # refresh }` sub-attrset is deliberately NOT passed through: the working
    # tree sets no mode key (auto = panel preferred = the exact live string
    # 1920x1080 @ 59.977 Hz), so auto already yields the tier mode.
    # Video wallpaper: awww-daemon is switched via its verified NixOS toggle
    # modules.awww.enable (modules/nixos/awww.nix) — false on basic-gui
    # (swaybg still image only, NEVER mpvpaper+awww together), true on full
    # (mpvpaper xor awww: one video source, never both; mpvpaper itself is
    # noctalia-plugin-driven per settings.toml mpvpaper plugin, so the
    # protocol requires the plugin's current video be stopped on basic-gui —
    # see measurement steps, no invented option path forces it).
    # wluma stays ENABLED in both tiers (ambient dimming is a saver, not a
    # cost): tier wluma labels (conservative/full) mark intent; settings stay
    # at upstream defaults ({}, as base) until measured — no invented TOML.
    # Lid ownership: base logind ignores the lid in ALL power states
    # (hosts/stellar/configuration.nix logind block) because niri owns
    # lock-only on lid-close (home-manager/niri.nix switch-events).
    # Both GUI tiers keep niri, so NO
    # logind override here (tty tiers restate ignore explicitly).
    # Tailscale + cloudflare-warp are UNTOUCHED in both tiers (todo 10
    # verdict: tailnet is the only off-LAN path; measurement holds them
    # constant across tiers).
    #
    # MEASURABLE IDLE DEFINITION (comparison protocol, same for both tiers):
    #   brightness 50% (`brightnessctl set 50%`), wallpaper state per tier
    #   (basic: swaybg still, awww off, noctalia mpvpaper plugin stopped;
    #   full: mpvpaper xor awww video running), tailscale connected + warp
    #   state HELD CONSTANT across both runs, 5min idle (no input, lid open),
    #   then `cat /sys/class/power_supply/BAT0/uevent` POWER_NOW.
    #   PASS bar: basic-gui POWER_NOW >= 15% lower than full-beautiful.
    #   LIVE PER-TIER IDLE RUNS ARE DEFERRED: they need rebooted boots into
    #   each spec (never `switch-to-configuration test` under running Niri —
    #   it kills the compositor). Exact user/F3 steps: boot spec entry from
    #   the bootloader → log in → apply conditions above → idle 5min →
    #   record POWER_NOW → reboot into the other spec → repeat. Do NOT
    #   invent idle-watt numbers; record real ones in
    #   .omo/evidence/battery-profiles/task-11-gui-specs.md (todo 12/F3).
    # Boot entries: after the todo-12 switch each spec gains a bootloader
    # entry backed by /nix/var/nix/profiles/system-specialisation-<name>.
    specialisation."basic-gui".configuration = {
      # Single-display saver tier: Niri stays, everything costly goes.
      services.power-profiles-daemon.enable = false;
      services.tlp.settings = {
        # Basic-gui band is 50-60 (todo 3 table); 50 chosen = most saving
        # inside the usable band. Base default 60 stays for non-spec boots.
        # HWP dynamic boost stays at base 1 (no ultra-style latency cliff).
        CPU_MAX_PERF_ON_BAT = mkForce 50;
      };
      # Radios conservative: full BT stack off (stronger than base
      # powerOnBoot=false). Safe: inputs are internal (i8042 kbd, I2C
      # touchpad per todo 5 — no BT input to strand). Wifi uplink (RTL8812AU)
      # + NetworkManager + tailscale stay exactly at base values.
      hardware.bluetooth.enable = mkForce false;
      # Video wallpaper daemon off: swaybg-still-only tier.
      modules.awww.enable = mkForce false;
      # Stylix reduced: opaque (1.0) kills transparency compositing cost.
      # Restates the four base keys from modules/nixos/stylix.nix:108-111.
      stylix.opacity.applications = mkForce 1.0;
      stylix.opacity.desktop = mkForce 1.0;
      stylix.opacity.popups = mkForce 1.0;
      stylix.opacity.terminal = mkForce 1.0;
      home-manager.users.inti.programs.niri.settings = {
        outputs = {
          "eDP-1" = {
            enable = mkForce cfg.displayTiers."basic-gui".outputs."eDP-1".enable;
            variable-refresh-rate = mkForce cfg.displayTiers."basic-gui".outputs."eDP-1".variable-refresh-rate;
            backdrop-color = mkForce cfg.displayTiers."basic-gui".outputs."eDP-1".backdrop-color;
            position = {
              x = mkForce cfg.displayTiers."basic-gui".outputs."eDP-1".position.x;
              y = mkForce cfg.displayTiers."basic-gui".outputs."eDP-1".position.y;
            };
          };
          "HDMI-A-1" = {
            enable = mkForce cfg.displayTiers."basic-gui".outputs."HDMI-A-1".enable;
          };
        };
        # Tier blurPasses = 0 (global blur off; per-window background-effect
        # in window-rules stays — tiered = passes only, noted, not silent).
        blur.passes = mkForce cfg.displayTiers."basic-gui".blurPasses;
        # Tier animations = false. The settings DSL has no verified `off`
        # switch (working tree only shows slowdown = 1.0), so the DSL-safe
        # equivalent is slowdown 0.0 = zero-duration = no animation frames.
        animations.slowdown = mkForce 0.0;
      };
    };
    specialisation."full-beautiful".configuration = {
      # Top tier = TODAY'S LIVE CONFIG restated explicitly (diff-checked
      # against the home-manager/niri.nix working tree, not HEAD: eDP-1 at
      # 0,840 VRR-on backdrop #001100 + HDMI-A-1 portrait at 1920,0 VRR-on
      # rotation-90, blur passes 3, animations slowdown 1.0, video wallpaper
      # mpvpaper xor awww, full perf, all radios available).
      services.power-profiles-daemon.enable = false;
      services.tlp.settings = {
        # Full perf 100 on BAT (base default is 60, so this is a real
        # per-tier delta, not a restatement).
        CPU_MAX_PERF_ON_BAT = mkForce 100;
      };
      # All radios available: BT stack ON (same value as
      # modules/nixos/system/system.nix:111). powerOnBoot stays false via
      # base power.nix (= today's boot state); wwan stays in
      # DEVICES_TO_DISABLE_ON_STARTUP (base). Nothing hard-disabled.
      hardware.bluetooth.enable = true;
      # Video wallpaper source available (xor mpvpaper — never both).
      # mkForce: base disables awww (hosts/stellar/configuration.nix) and
      # specialisations inherit the parent config, so a plain true would
      # conflict (toplevel eval error 2026-09-12); mirrors basic-gui's
      # mkForce false above.
      modules.awww.enable = mkForce true;
      # Stylix full: restates the four base opacities
      # (modules/nixos/stylix.nix:108-111) so the tier is grep-able.
      stylix.opacity.applications = 0.90;
      stylix.opacity.desktop = 0.4;
      stylix.opacity.popups = 0.92;
      stylix.opacity.terminal = 0.4;
      home-manager.users.inti.programs.niri.settings = {
        outputs = {
          "eDP-1" = {
            enable = mkForce cfg.displayTiers."full-beautiful".outputs."eDP-1".enable;
            variable-refresh-rate =
              mkForce
                cfg.displayTiers."full-beautiful".outputs."eDP-1".variable-refresh-rate;
            position = {
              x = mkForce cfg.displayTiers."full-beautiful".outputs."eDP-1".position.x;
              y = mkForce cfg.displayTiers."full-beautiful".outputs."eDP-1".position.y;
            };
          };
          "HDMI-A-1" = {
            enable = mkForce cfg.displayTiers."full-beautiful".outputs."HDMI-A-1".enable;
            variable-refresh-rate =
              mkForce
                cfg.displayTiers."full-beautiful".outputs."HDMI-A-1".variable-refresh-rate;
            # Shape translation: tier data carries top-level `rotation`
            # (todo 9); the HM module nests it under transform (working
            # tree niri.nix:69-71). Value consumed, not duplicated.
            transform.rotation = mkForce cfg.displayTiers."full-beautiful".outputs."HDMI-A-1".rotation;
            position = {
              x = mkForce cfg.displayTiers."full-beautiful".outputs."HDMI-A-1".position.x;
              y = mkForce cfg.displayTiers."full-beautiful".outputs."HDMI-A-1".position.y;
            };
          };
        };
        blur.passes = mkForce cfg.displayTiers."full-beautiful".blurPasses;
        # Restates today's slowdown 1.0 (niri.nix:203) against basic's 0.0.
        animations.slowdown = mkForce 1.0;
      };
    };
    # ── TODO 11 BLOCK END ──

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
    ];
  };
}
