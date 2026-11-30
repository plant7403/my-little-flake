{ ... }: {
  # disko.imageBuilder.imageFormat = "qcow2";
  disko.devices = {
    disk = {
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
            "umask=0077"
          ];
        };
        luks.size = "100%";
        luks.content = {
          type = "luks";
          name = "nvme-crypt";
          #passwordFile = config.sops.secrets."encryption/stellar".path;
          settings = {
            allowDiscards = true;
            # keyFile = config.sops.secrets."encryption/stellar".path; # !!! IS ACTUALY CLEVIS
          };
          #additionalKeyFiles = config.sops.secrets."encryption/stellar".path;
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
                "compress=zstd:1"
                "noatime"
                "discard=async"
              ];
            };
            "/@HOME" = {
              mountpoint = "/home";
              mountOptions = [
                "compress=zstd:1"
                "noatime"
                "discard=async"
              ];
            };
            "/@NIX" = {
              mountpoint = "/nix";
              mountOptions = [
                "compress=zstd:1"
                "noatime"
                "discard=async"

              ];
            };
            "/@PERSIST" = {
              mountpoint = "/persist";
              mountOptions = [
                "compress=zstd:1"
                "noatime"
                "discard=async"
              ];
            };
            "/@LOG" = {
              mountpoint = "/var/log";
              mountOptions = [
                "compress=zstd:1"
                "noatime"
                "discard=async"
              ];
            };
            "/@SNAPSHOTS" = {
              mountpoint = "/.snapshots";
              mountOptions = [
                "compress=zstd:1"
                "noatime"
                "discard=async"
              ];
            };
            "/@HOME/.snapshots" = {
              # mountpoint = "/home/.snapshots";
              mountOptions = [
                "auto"
                "nofail"
                "compress=zstd:1"
                "noatime"
                "discard=async"
                # nofail
              ];
            };
            "/@BEESHOME" = {
              mountpoint = "/.beeshome";
              mountOptions = [
                "compress=zstd:1"
                "noatime"
                "discard=async"
              ];
            };
            "/@SWAP" = {
              mountpoint = "/.swapvol";
              swap.swapfile.size = "16G";
            };
          };
        };
      };
    };
    # nodev."/" = {
    #   fsType = "tmpfs";
    #   mountOptions = [
    #     "size=8G"
    #     "defaults"
    #     "mode=755"
    #   ];
    # };
  };

  fileSystems."/var/log".neededForBoot = true;
  fileSystems."/persist".neededForBoot = true;
  fileSystems."/home".neededForBoot = true;
  # fileSystems."/".neededForBoot = true;

  sops.secrets."encryption/stellar" = { };

}
