{
  config,
  lib,
  ...
}:
{
  disko.devices = {
    disk = {

      ##
      ###########
      nvme.type = "disk";
      nvme.device = "/dev/nvme0n1";
      nvme.content.type = "gpt";
      nvme.content.partitions = {
        ESP.size = "512M";
        ESP.type = "EF00";
        ESP.content = {
          type = "filesystem";
          format = "vfat";
          mountpoint = "/boot";
          mountOptions = [
            "defaults"
            "discard"
          ];
        };
        luks.size = "90%";
        luks.content = {
          type = "luks";
          name = "nvme-crypt";
          #passwordFile = config.sops.secrets."encryption/stellar".path;
          #settings = {
          #  allowDiscards = false;
          #  keyFile = config.sops.secrets."encryption/stellar".path;
          #};
          #luks.content.additionalKeyFiles = config.sops.secrets."encryption/stellar".path;
          content.type = "btrfs";
          content.extraArgs = [ "-f" ];
          content.postCreateHook =
            # syntax: sh
            ''
              MNTPOINT=$(mktemp -d)
              mount "/dev/mapper/nvme-crypt" "$MNTPOINT" -o subvol=/
              trap 'umount $MNTPOINT; rm -rf $MNTPOINT' EXIT
              btrfs subvolume snapshot -r $MNTPOINT/@ROOT $MNTPOINT/@ROOT-BLANK
              MNTPOINT=$(mktemp -d)
              mount "/dev/mapper/nvme-crypt" "$MNTPOINT" -o subvol=/
              trap 'umount $MNTPOINT; rm -rf $MNTPOINT' EXIT
              btrfs subvolume snapshot -r $MNTPOINT/@HOME $MNTPOINT/@HOME-BLANK
            '';
          content.subvolumes = {
            "/@ROOT" = {
              mountpoint = "/";
              mountOptions = [
                "compress=zstd:10"
                "atime"
              ];
            };
            "/@HOME" = {
              mountpoint = "/home";
              mountOptions = [
                "compress=zstd:5"
                "noatime"
              ];
            };
            "/@NIX" = {
              mountpoint = "/nix";
              mountOptions = [
                "compress=zstd:10"
                "noatime"
              ];
            };
            "/@PERSIST" = {
              mountpoint = "/persist";
              mountOptions = [
                "compress=zstd:5"
                "noatime"
              ];
            };
            "/@LOG" = {
              mountpoint = "/var/log";
              mountOptions = [
                "compress=zstd:15"
                "atime"
              ];
            };
            "/@SNAPSHOTS" = {
              mountpoint = "/.snapshots";
              mountOptions = [
                "compress=zstd:20"
                "noatime"
              ];
            };
            "/@BEESHOME" = {
              mountpoint = "/.beeshome";
              mountOptions = [
                "compress=zstd:20"
                "noatime"
              ];
            };
            /*
              "/@SWAP" = {
                mountpoint = "/.swapvol";
                swap.swapfile.size = "8G";
                mountOptions = [
                  "noatime"
                ];
              };
            */
          };
        };
      };
    };
  };
  #nodev = {
  #"/tmp" = {
  #fsType = "tmpfs";
  #mountOptions = [
  #"size=200M"
  #];
  #};
  #};

  fileSystems."/var/log".neededForBoot = true;
  fileSystems."/persist".neededForBoot = true;
  fileSystems."/home".neededForBoot = true;

  sops.secrets."encryption/stellar" = { };
  sops.age.keyFile = "/persist/sops-nix/key.txt";

}
