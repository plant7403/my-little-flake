# TEST-ONLY VM harness — shared base for all VMs under tests/vms/.
#
# Resource budget (my-little-flake-f1s2; host stellar: 8 cores / ~16G RAM):
# - Per-VM cost = vmVariant memorySize + ~0.5G QEMU overhead. Small guests
#   override to 2048M/2c/headless; full/desktop inherit the
#   4096M/4c/graphics default below; boot.nix drives its builder via
#   disko.memSize + --build-memory (separate knob, NOT vmVariant).
# - Rule: max 2 running VMs AND `free -g` avail >= sum + 2G headroom AND
#   load < 8; builds SEQUENTIAL (never parallel nix builds + running VMs).
# - Pre-launch check: `uptime && free -g` (tiered-test-vms Phase-B gate is
#   stricter: load<8 + 9G avail). Do NOT lower the 4096 default while
#   .omo/plans/tiered-test-vms.md:63 mandates it (todo:3 gated) — revisit
#   the lighter-default sub-item only after that plan lands.
#
# TEST MATERIAL NOTICE:
# - tests/vms/test-age-key.txt (mode 0600) is a throwaway age identity
#   generated with `age-keygen` for VM QA only. It is NOT a real secret:
#   it decrypts nothing but tests/vms/test-secrets.enc.yaml, whose single
#   payload (`encryption.stellar`) is a fake passphrase.
# - NEVER point this key at real secret files, and NEVER reuse it outside
#   tests/vms/. Real host secrets live under secrets/ (sops) and secretdir/
#   (git-crypt) and must never be referenced from here.
#
# Conventions (mirror the stellar host where VM-safe):
# - Login user IS `inti` (uid 1000), matching autologin/polkit/trusted-users
#   expectations on stellar. Groups mirror hosts/common/users/inti.nix
#   (wheel, networkmanager, audio, video). Password is a documented test
#   value via `initialPassword`; `mutableUsers` stays true (default) so it
#   applies — unlike inti.nix, which uses a sops-managed hashedPasswordFile
#   with `mutableUsers = false`.
# - Bootloader is plain systemd-boot (`enable = true`, NO mkForce): VMs never
#   import the secure-boot module used on stellar, so there is nothing to
#   override (per R1-oracle).
# - qemu-guest profile is imported via `modulesPath` (flake-safe; no
#   <nixpkgs> angle import). The host hardware profile is NEVER imported.
# - sops-nix test wiring: `sops.defaultSopsFile` is mkForce-redirected to the
#   repo-local TEST material above, and `sops.age.keyFile` points at the
#   /etc-provisioned copy of the TEST key (sops-nix forbids store paths, so
#   environment.etc materializes it at activation, mode 0600). The bare
#   declaration `sops.secrets."encryption/stellar"` (as in
#   hosts/stellar/disk-config.nix:137) resolves inside VMs without touching
#   real secrets. Downstream (Todo 3) enables the commented-out
#   `passwordFile`/`keyFile` reference via mkForce against
#   `config.sops.secrets."encryption/stellar".path` — ALWAYS consume that
#   `.path` attribute, never hardcode /run/secrets.
# - Hostname defaults to "vm-test" via mkDefault; each per-VM file sets its
#   own with mkForce.
# - Firewall is OFF by default for QA convenience; a per-VM file may tighten
#   it to SSH-only.
# - Declares ZERO host iron: no secure-boot module, no TPM disk-unlock
#   helper, no host hardware profile, no real secret paths. (Keep the three
#   corresponding module/file names out of this file entirely — even in
#   comments — so the Todo-1 zero-iron grep guard keeps printing 0.)
{
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
  ];

  networking.hostName = lib.mkDefault "vm-test";

  # --- VM guest platform ---
  # NOTE: these live under a nested `virtualisation` attr — `vmVariant` is an
  # extended NixOS module set, so the real option path is
  # `virtualisation.vmVariant.virtualisation.cores`, NOT
  # `virtualisation.vmVariant.cores` (same idiom as tests/vms/pluto.nix).
  virtualisation.vmVariant = {
    virtualisation = {
      memorySize = 4096;
      cores = 4;
      graphics = true;
    };
  };

  # --- Bootloader (plain systemd-boot; the SB module is never imported here) ---
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # --- Placeholder root fs (assertion-only for `flake check` on toplevel) ---
  # `build-vm` overrides this via vmVariant (tmpfs `/` when diskImage==null,
  # qemu-vm.nix mkVMOverride), and Todo 3's disko declares the real layout
  # for vm-boot — so this mkDefault never reaches a booted guest.
  fileSystems."/" = lib.mkDefault {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  # --- Login user (mirrors hosts/common/users/inti.nix identity) ---
  users.mutableUsers = lib.mkDefault true;
  users.users."inti" = {
    isNormalUser = true;
    uid = 1000;
    description = "inti (VM test login)";
    group = "users";
    extraGroups = [
      "wheel"
      "networkmanager"
      "audio"
      "video"
    ];
    # TEST-ONLY password for VM QA logins. Never use on real hardware.
    initialPassword = "vm-test";
  };

  # --- sops-nix TEST wiring (redirects bare secret declarations here) ---
  # Requires the sops-nix NixOS module (already a flake input); the per-VM
  # flake entry (Todo 2) adds `sops-nix.nixosModules.sops` to `modules`.
  # `sops.age.keyFile` rejects store paths (type `path not in the Nix store`,
  # same reason stellar uses /persist/...), so the TEST key is provisioned
  # via environment.etc (mode 0600) and referenced by its /etc runtime path.
  environment.etc."vm-test-age-key.txt" = {
    source = ./test-age-key.txt;
    mode = "0600";
  };
  sops.age.keyFile = lib.mkForce "/etc/vm-test-age-key.txt";
  sops.defaultSopsFile = lib.mkForce ./test-secrets.enc.yaml;
  # Bare declaration, same shape as hosts/stellar/disk-config.nix:137.
  # Resolves via defaultSopsFile above; secret lands at
  # `config.sops.secrets."encryption/stellar".path` (stable for Todo 3).
  sops.secrets."encryption/stellar" = { };

  # --- QA network posture: firewall off (per-VM may go SSH-only) ---
  networking.firewall.enable = lib.mkDefault false;

  # --- Baseline to keep the module self-contained in eval ---
  system.stateVersion = lib.mkDefault "25.11";
}
