# vm-tty — minimal headless TTY QA VM (build-vm + serial console).
#
# TEST-ONLY: user `inti` with test password `vm-test` (see common.nix).
# No disko, no LUKS, no desktop, no hardware-configuration, no real secrets.
{ lib, ... }:
{
  imports = [ ./common.nix ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "vm-tty";

  # Lighter than common.nix (4096/4) — host runs hot (~8.6 load).
  # NOTE: vmVariant is a full machine submodule (not flat keys), so VM
  # resources nest under `virtualisation`. mkForce also drops common.nix's
  # flat keys, which current nixpkgs no longer accepts here.
  virtualisation.vmVariant = lib.mkForce {
    virtualisation = {
      memorySize = 2048;
      cores = 2;
      graphics = false;
    };
  };

  # Serial console: serial-getty@ttyS0 spawns from this cmdline.
  boot.kernelParams = [ "console=ttyS0,115200n8" ];

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = lib.mkDefault true;
  };
}
