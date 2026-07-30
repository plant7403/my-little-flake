{
  disko.devices = {
    disk = {
      nvme0n1 = {
	device = "/dev/nvme0n1";
        type = "disk";
        content = {
          type = "gpt";
          partitions = {
            nvme0n1p1 = {
              type = "EF00";
              size = "500M";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };

            nvme0n1p2 = {
              size = "100%";
              content = {
                type = "bcachefs";
                filesystem = "mounted_subvolumes_in_multi";
                label = "group_a.nvme0n2";
                extraFormatArgs = [
                  "--discard"
                ];
              };
            };
          };
        };
      };
    };

    bcachefs_filesystems = {
      # Example showing mounted subvolumes in a multi-disk configuration.
      mounted_subvolumes_in_multi = {
        type = "bcachefs_filesystem";
        # passwordFile = "/tmp/secret.key";
        extraFormatArgs = [
          "--compression=lz4"
          "--background_compression=lz4"
        ];


        subvolumes = {
          # Subvolume name is different from mountpoint.
          "subvolumes/persist/root" = {
            mountpoint = "/persist";
            mountOptions = [ "verbose" ];
          };
          # Subvolume name is the same as the mountpoint.
          "subvolumes/persist/home" = {
            mountpoint = "/persist/home";
          };
          # Nested subvolume doesn't need a mountpoint as its parent is mounted.
          "subvolumes/persist/home/inti" = {
          };
          # Parent is not mounted so the mountpoint must be set.
          "subvolumes/nix" = {
            mountpoint = "/nix";
          };
        };
      };
    };
    nodev."/" = {
      fsType = "tmpfs";
      mountOptions = [
        "size=8G"
        "defaults"
        "mode=755"
      ];
    };
  };

  # fileSystems."/var/log".neededForBoot = true;
  # fileSystems."/persist".neededForBoot = true;
  # fileSystems."/home".neededForBoot = true;

  # sops.secrets."encryption/stellar" = { };
  # sops.age.keyFile = "/persist/sops-nix/key.txt";

}
