# pluto — Raspberry Pi 4B (aarch64-linux), minimal base.
#
# Answers to the setup questions (2026-09-23):
#   role      = minimal base (headless, no desktop/GUI, no stellar services)
#   build     = SD image cross-built from stellar (x86_64)
#   stack     = full stellar stack wiring (sops + home-manager inti);
#               impermanence stays OFF until the USB-SSD disk layout is fixed
#   net/boot  = Ethernet DHCP, image dd'd to USB-SSD (Pi 4 USB boot) or SD
#
# Build on stellar:
#   nix build .#nixosConfigurations.pluto.config.system.build.sdImage
#   # dd the resulting *.img (zst-compressed) to the USB-SSD, e.g.:
#   #   zstd -d -c result/sd-image/*.img.zst | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
#   # First boot: SSH as inti on port 3370 (shared hardened SSH, key-only):
#   #   ssh -p 3370 inti@<dhcp-ip>   (key from hosts/common/users/inti.nix)
#   # Password login needs secrets/pluto/secrets.yaml (see ./sops.nix).
#
# Owner follow-ups (not wired here on purpose):
#   - `sops secrets/pluto/secrets.yaml` create (age key from the Pi host key)
#   - static IP / WiFi via networking.* (currently DHCP + wired)
#   - impermanence: enable modules.impermanence once the USB-SSD
#     partition layout (disk-config/disko) is decided — stellar uses
#     disk="nvme", which does NOT apply to the Pi.
{
  inputs,
  outputs,
  lib,
  modulesPath,
  ...
}:
{
  imports = [
    # Produces system.build.sdImage (aarch64). Same image boots from
    # SD card or USB-SSD on the Pi 4 (USB boot via EEPROM).
    (modulesPath + "/installer/sd-card/sd-image-aarch64.nix")
    ./sops.nix
    ../common/users/inti.nix
    ../common/users/root.nix
  ]
  # Shared repo modules (modules.frameworks, modules.hardware, …) —
  # same source as stellar; only x86-only options stay disabled.
  ++ builtins.attrValues outputs.nixosModules;

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

  networking = {
    useDHCP = lib.mkDefault true;
    # Wired-first: leave wireless disabled until the owner adds an SSID.
    wireless.enable = lib.mkDefault false;
    firewall.enable = lib.mkDefault true;
  };

  # Pi 4B boot is U-Boot/extlinux via sd-image — never systemd-boot/grub.
  boot.loader.grub.enable = lib.mkDefault false;
  boot.loader.systemd-boot.enable = lib.mkDefault false;
  hardware.enableRedistributableFirmware = lib.mkDefault true;

  # Shared system module provides hostname + hardened SSH (port 3370,
  # key-only, forwarding locked down — same as stellar) + daily GC.
  # NOTE: SSH listens on 3370 here, not 22.
  modules.system = {
    ssh = true;
    cleanup = true;
    autoupdate = false;
    hardening = false;
    info = {
      hostname = "pluto";
      platform = "aarch64-linux";
      user = "inti";
    };
  };

  # Full-stack wiring, minimal weight: home-manager inti on the tiny
  # pluto variant (home-manager/pluto.nix). Desktop/GUI lives in
  # stellar.nix/home.nix and stays out. Impermanence intentionally off.
  modules.frameworks = {
    lix = false;
    nh = true;
    ghtoken = false;
    flakeHub = false;
    homeManager = {
      enable = true;
      # Minimal Pi variant (./pluto.nix) — NOT home.nix, which pulls the
      # full desktop + chaotic (headless Pi stays lean; untested on aarch64).
      variant = "pluto.nix";
    };
    distributed = false;
  };

  system.stateVersion = "25.11";
}
