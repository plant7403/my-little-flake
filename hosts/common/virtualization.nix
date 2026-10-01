{ pkgs, ... }:
{
  # Enable common container config files in /etc/containers
  virtualisation.containers.enable = true;
  virtualisation = {
    podman = {
      enable = true;
      # Create a `docker` alias for podman, to use it as a drop-in replacement
      dockerCompat = true;
      # Required for containers under podman-compose to be able to talk to each other.
      defaultNetwork.settings.dns_enabled = true;
    };

    # my-little-flake-jz34: libvirtd for the noctalia tiobaka/vm-manager
    # plugin (bar widget polls `virsh -c qemu:///system list --all`, Console
    # button launches `virt-viewer`). swtpm enables emulated TPM for guests.
    # NOTE: NixOS names the access group "libvirtd" (upstream README says
    # "libvirt"); inti joins it via hosts/common/users/inti.nix ifTheyExist.
    # my-little-flake-oen4: full pkgs.qemu (was qemu_kvm) — qemu_kvm is
    # host-arch-only (i386/x86_64 targets) and cannot run the emulated
    # aarch64 pluto VM (needs qemu-system-aarch64 TCG). Larger closure.
    libvirtd = {
      enable = true;
      qemu = {
        package = pkgs.qemu;
        swtpm.enable = true;
      };
    };
  };

  # my-little-flake-oen4: build aarch64 guests (pluto VM image) on x86_64
  # stellar. Registers qemu-user binfmt + adds aarch64-linux to
  # nix.settings.extra-platforms (via addEmulatedSystemsToNixSandbox),
  # so aarch64 derivations build locally; most of the closure still
  # substitutes from cache.nixos.org.
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  environment.systemPackages = with pkgs; [
    libvirt # virsh client for tiobaka/vm-manager
    virt-viewer # Console button backend for tiobaka/vm-manager
    virt-manager # full GUI: shows defined-but-off domains, start/stop console
  ];
}
