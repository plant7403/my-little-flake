{ pkgs, ... }:
{
  virtualisation.virtualbox.host.enable = true;
  #virtualisation.virtualbox.host.enableKvm = true;
  users.extraGroups.vboxusers.members = [ "egor" ];
  #boot.kernelPackages = pkgs.linuxPackages_latest.virtualbox;
  #boot.kernelPackages = pkgs.linuxPackages_cachyos;
  virtualisation.libvirtd = {
    enable = false;
    qemu = {
      package = pkgs.qemu_kvm;
      runAsRoot = true;
      swtpm.enable = true;
      /*
        ovmf = {
          enable = true;
          packages = [
            (pkgs.OVMF.override {
              secureBoot = true;
              tpmSupport = true;
            })
          ];
        };
      */
    };
  };
}
