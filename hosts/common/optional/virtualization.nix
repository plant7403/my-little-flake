{ pkgs, ... }:
{
  users.extraGroups.vboxusers.members = [
    "egor"
    #"inti"
  ];
  virtualisation = {
    virtualbox.host.enable = true;
    tpm.enable = true;
    libvirtd.enable = false;
    qemu.enable = true;
    waydroid = true;

    directBoot.enable = true;
    programs.virt-manager.enable = true;
    users.users.egor.extraGroups = [ "libvirtd" ];
    environment.systemPackages = [
      pkgs.gnome-boxes
    ];
  };
}
