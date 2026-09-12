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

      # ── PCIe/ASPM + runtime PM + SATA + audio (todo 4 owns the values) ──
      # RUNTIME_PM_ON_BAT, PCIE_ASPM_ON_BAT, SATA_LINKPWR_ON_BAT,
      # DISK_APM_LEVEL_ON_BAT, AHCI_RUNTIME_PM_ON_BAT — verify-first
      # (NVMe-only host per disk-config.nix, may be no-ops). Nothing set
      # here yet so todo 4 appends without touching the CPU block above.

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
  };
}
