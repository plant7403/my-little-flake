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

      # ── Charge thresholds 40-80 (todo 6 verify-first) ──
      # Lenovo IdeaPad 81X1 exposes no charge_control_* nodes (task 1), so
      # until `tlp-stat -b` proves support these are a harmless no-op.
      # Do NOT claim thresholds active; todo 6 downgrades to document-only
      # if hardware reports unsupported.
      START_CHARGE_THRESH_BAT0 = 40;
      STOP_CHARGE_THRESH_BAT0 = 80;
      RESTORE_THRESHOLDS_ON_BAT = 1;

      # ── PCIe/ASPM + runtime PM + SATA + audio (todo 4 owns the values) ──
      # RUNTIME_PM_ON_BAT, PCIE_ASPM_ON_BAT, SATA_LINKPWR_ON_BAT,
      # DISK_APM_LEVEL_ON_BAT, AHCI_RUNTIME_PM_ON_BAT — verify-first
      # (NVMe-only host per disk-config.nix, may be no-ops). Nothing set
      # here yet so todo 4 appends without touching the CPU block above.

      # ── USB autosuspend (todo 5 owns the values) ──
      # USB_AUTOSUSPEND, USB_DENYLIST (0bda:8812, YubiKey, 06cb:00be,
      # input VID:PIDs), USB_EXCLUDE_AUDIO, USB_EXCLUDE_BTUSB.

      # ── Radios + wifi powersave (todo 6 owns the values) ──
      # WIFI_PWR_ON_BAT, WOL_DISABLE, DEVICES_TO_DISABLE_ON_STARTUP.
      # Single wifi-powersave source of truth decided in todo 6 — do not
      # stack NetworkManager powersave + WIFI_PWR + iwlwifi power_save.
    };
  };
}
