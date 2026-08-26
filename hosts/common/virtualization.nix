{ pkgs, ... }:
{
  virtualisation.virtualbox.host.enable = true;
  # virtualisation.virtualbox.host.enableWebService = true;
  # virtualisation.virtualbox.host.enableKvm = true;
  users.extraGroups.vboxusers.members = [ "inti" ];
  # boot.kernelPackages = pkgs.linuxPackages_latest.virtualbox;
  # boot.kernelPackages = pkgs.linuxPackages_cachyos;
  virtualisation.libvirtd.dbus.enable = true;
  virtualisation.libvirtd.onBoot = "ignore";
  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      # package = pkgs.qemu_kvm;
      runAsRoot = true;
      swtpm.enable = true;
    };
  };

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
  };

}
