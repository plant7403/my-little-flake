# vm-pluto — emulated aarch64 UEFI guest of the REAL pluto host config.
#
# TEST-ONLY: user `inti` with test password `vm-test` (sops password
# neutralized below); no disko, no LUKS, no Pi iron, no real secrets.
#
# Connected layout (tiered-test-vms rule): imports the REAL
# ../../hosts/pluto/configuration.nix and retargets only the VM layer
# (all overrides lib.mkForce):
# - Pi hardware module is NOT imported (flake entry omits
#   nixos-hardware raspberry-pi-4) — default kernel has virtio; the
#   RPi kernel does not. qemu-guest profile comes via ./common.nix.
# - sd-image module (imported by the pluto config) enables extlinux —
#   mkForced off here; plain systemd-boot (common.nix) wins over pluto's
#   mkDefault-off. ESP/systemd-boot is what images.qemu-efi boots via AAVMF.
# - users/inti/password (neededForUsers, real secrets/common.yaml) is
#   redirected to the TEST file+key; hashedPasswordFile is nulled and the
#   test password applies (mutableUsers forced true).
# - home-manager/sops.nix keys its defaultSopsFile off the hostname —
#   redirected to the TEST file (no vm-pluto secrets file exists).
# - Shared hardened sshd stays (port 3370); password auth is opened and the
#   publickey-only extraConfig is dropped for QA.
#
# Build (unconditional nixosConfigurations entry `pluto-vm`, NOT the
# `.#vm-pluto-vm` run script — an aarch64 run-vm script cannot execute on
# the x86_64 host):
#   nix build .#nixosConfigurations.pluto-vm.config.system.build.images.qemu-efi \
#     --out-link /tmp/vm-pluto-img
#   # → /tmp/vm-pluto-img/nixos.qcow2 (qcow2 + ESP + systemd-boot, AAVMF-ready)
# Define/start under libvirt (needs pkgs.qemu on the host — qemu_kvm has no
# aarch64 emulation — plus boot.binfmt.emulatedSystems for the build):
#   virsh define /tmp/vm-pluto.xml && virsh start vm-pluto
# NOTE: `.#vm-pluto` (vmDefs toplevel) only cross-checks the guest closure;
# the bootable artifact is images.qemu-efi above.
{
  config,
  inputs,
  lib,
  modulesPath,
  ...
}:
{
  imports = [
    ./common.nix
    ../../hosts/pluto/configuration.nix
    # The real pluto config pulls every repo module via
    # `builtins.attrValues outputs.nixosModules`, which includes
    # modules/nixos/stylix.nix — and that module sets the `stylix.*` options.
    # The upstream provider normally arrives via the flake's
    # `nixosConfigurations.pluto` entry, but `mkVm` (flake.nix) builds this VM
    # from the vmDefs module list only, so evaluation would fail with
    # "The option `stylix` does not exist". `specialArgs` carries `inputs`.
    inputs.stylix.nixosModules.stylix
  ];

  # The pluto host config imports the SD-card image module (extlinux +
  # legacy system.build.image), which clashes with the UEFI qemu-efi image
  # variant (disk-image.nix also defines system.build.image). A VM is not an
  # SD card — drop the module instead of overriding each of its settings.
  disabledModules = [ (modulesPath + "/installer/sd-card/sd-image-aarch64.nix") ];

  # pluto sets this as an attrset via modules.system.info.platform;
  # the VM layer takes the whole option with a plain string.
  nixpkgs.hostPlatform = lib.mkForce "aarch64-linux";

  networking.hostName = lib.mkForce "vm-pluto";

  # --- UEFI guest, not SD/extlinux ---
  boot.loader.generic-extlinux-compatible.enable = lib.mkForce false;
  boot.loader.systemd-boot.enable = lib.mkForce true;
  boot.loader.efi.canTouchEfiVariables = lib.mkForce true;
  # images.qemu-efi populates the disk; the SD label does not exist there.
  fileSystems."/" = lib.mkForce {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  # aarch64 virt machine serial is pl011 (ttyAMA0), not 8250 (ttyS0).
  boot.kernelParams = [ "console=ttyAMA0,115200n8" ];

  # --- Test user instead of the sops-managed password ---
  users.mutableUsers = lib.mkForce true;
  users.users.inti.hashedPasswordFile = lib.mkForce null;
  users.users.inti.initialPassword = lib.mkForce "vm-test";
  # common.nix and hosts/common/users/inti.nix both set this plainly.
  users.users.inti.description = lib.mkForce "inti (vm-pluto test login)";
  # Redirect the neededForUsers secret at the real path to TEST material
  # (same bytes the image builder can decrypt; never real secrets).
  sops.secrets."users/inti/password".sopsFile = lib.mkForce ./test-secrets.enc.yaml;
  sops.secrets."users/inti/password".key = lib.mkForce "encryption/stellar";

  # home-manager/sops.nix keys defaultSopsFile off osConfig hostname —
  # no home-manager/secrets/vm-pluto/secrets.yaml exists, so redirect.
  # (No home secrets are declared; the file is never decrypted.)
  home-manager.users.inti.sops.defaultSopsFile = lib.mkForce ./test-secrets.enc.yaml;

  # Shared modules knobs that must stay off inside the VM.
  modules.system.autoupdate = lib.mkForce false;

  # --- QA SSH on the shared hardened sshd (port 3370, key+password) ---
  services.openssh.settings.PasswordAuthentication = lib.mkForce true;
  services.openssh.extraConfig = lib.mkForce "";

  # Lighter than common.nix (4096/4) — host runs hot; TCG guest needs less.
  # (vmVariant only shapes system.build.vm, not images.qemu-efi.)
  virtualisation.vmVariant = lib.mkForce {
    virtualisation = {
      memorySize = 2048;
      cores = 2;
      graphics = false;
    };
  };

  system.stateVersion = lib.mkDefault "25.11";
}
