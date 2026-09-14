{
  lib,
  config,
  inputs,
  ...
}:
with lib;
let
  # Shorter name to access final settings a
  # user of restore-root.nix module HAS ACTUALLY SET.
  # cfg is a typical convention.
  cfg = config.modules.impermanence;
  inherit (lib) filterAttrs mkIf;
  regularSecrets = filterAttrs (_n: v: !v.neededForUsers) config.sops.secrets;
in
{
  # Declare what settings a user of this "restore-root.nix" module CAN SET.
  options.modules.impermanence = {
    enable = mkEnableOption "restore-root service";
    disk = mkOption {
      type = types.str;
      default = "default";
    };
  };

  imports = [
    inputs.impermanence.nixosModules.impermanence
  ];
  config = mkMerge [
    (mkIf cfg.enable {
      environment.persistence = {
        "/persist" = {
          hideMounts = true;
          allowTrash = false;
          directories = [
            "/root"
            "/var/lib/nixos"
            "/var/lib/fprint"
            "/var/lib/power-profiles-daemon"
            "/var/lib/systemd/coredump"
            "/var/lib/systemd/rfkill"
            "/var/lib/systemd/timers"
            "/var/lib/sbctl"
            "/var/lib/sops-nix"
            "/var/lib/usbguard"
            "/var/lib/NetworkManager"
            "/var/lib/bluetooth"
            "/var/lib/upower"
            "/var/spool"
            "/srv"
            "${config.boot.lanzaboote.measuredBoot.pcrlockDirectory}"
          ];
          files = [
            {
              file = "/etc/machine-id";
              method = "symlink";
            }
          ];
        };
      };

      programs.fuse.userAllowOther = true;
      /*
        system.activationScripts.persistent-dirs.text =
             let
               mkHomePersist =
                 user:
                 lib.optionalString user.createHome ''
                   mkdir -p /persist/${user.home}
                   chown ${user.name}:${user.group} /persist/${user.home}
                   chmod ${user.homeMode} /persist/${user.home}
                 '';
               users = lib.attrValues config.users.users;
             in
             lib.concatLines (map mkHomePersist users);
      */
      security.sudo.extraConfig = ''
        # rollback results in sudo lectures after each reboot
        Defaults lecture = never
        Defaults timestamp_timeout = 15
        # Defaults passprompt="^G[sudo] password for %p: "
      '';

      boot.initrd = {
        enable = true;
        systemd.enable = true;
        supportedFilesystems = [
          "btrfs"
          "encfs"
          "cryfs"
        ];

        # systemd.services."restore-root" = {
        #   description = "Rollback btrfs rootfs";
        #   wantedBy = [ "initrd.target" ];
        #   requires = [
        #     "initrd.target"
        #   ];
        #   after = [
        #     "initrd-root-device.target"
        #     "systemd-cryptsetup@enc.service"
        #   ];
        #   before = [ "sysroot.mount" ];
        #   unitConfig.DefaultDependencies = "no";
        #   serviceConfig.Type = "oneshot";
        #   script = ''
        #     mkdir -p /mnt

        #     # We first mount the btrfs root to /mnt
        #     # so we can manipulate btrfs subvolumes.
        #     mount -o subvol=/ /dev/mapper/${cfg.disk}-crypt /mnt

        #     # While we're tempted to just delete /@ROOT and create
        #     # a new snapshot from /@ROOT-BLANK, /@ROOT is already
        #     # populated at this point with a number of subvolumes,
        #     # which makes `btrfs subvolume delete` fail.
        #     # So, we remove them first.
        #     #
        #     # /@ROOT contains subvolumes:
        #     # - /@ROOT/var/lib/portables
        #     # - /@ROOT/var/lib/machines
        #     #
        #     # I suspect these are related to systemd-nspawn, but
        #     # since I don't use it I'm not 100% sure.
        #     # Anyhow, deleting these subvolumes hasn't resulted
        #     # in any issues so far, except for fairly
        #     # benign-looking errors from systemd-tmpfiles.
        #     btrfs subvolume list -o /mnt/@ROOT |
        #     cut -f9 -d' ' |
        #     while read subvolume; do
        #       echo "deleting /$subvolume subvolume..."
        #       btrfs subvolume delete "/mnt/$subvolume"
        #     done &&
        #     echo "deleting /@HOME subvolume..." &&
        #     btrfs subvolume delete /mnt/@HOME

        #     echo "restoring blank /@HOME subvolume..." &&
        #     btrfs subvolume snapshot /mnt/@HOME-BLANK /mnt/@HOME

        #     echo "deleting /@ROOT subvolume..." &&
        #     btrfs subvolume delete /mnt/@ROOT

        #     echo "restoring blank /@ROOT subvolume..." &&
        #     btrfs subvolume snapshot /mnt/@ROOT-BLANK /mnt/@ROOT

        #     # Once we're done rolling back to a blank snapshot,
        #     # we can unmount /mnt and continue on the boot process. &&
        #     umount /mnt
        #   '';
        # };
      };
      system.activationScripts."createPersistentStorageDirs".deps = [
        "var-lib-private-permissions"
        "users"
        "groups"
      ];
      # ONE-SHOT 2026-09-14 (my-little-flake-py8): seed /persist copy of
      # .config/agent-of-empires from the owner tree shadowed underneath the
      # fresh bind mount. First persist activation (gen 12ncfay) mounted an
      # empty persist dir over the live Sep-02 aoe state, hiding sessions +
      # config.toml. Guarded + idempotent: only copies while the persist side
      # still lacks config.toml; ensures the mount unit active at the end.
      # REMOVE after verified (follow-up commit), it is a no-op afterwards.
      system.activationScripts.aoePersistRescue.text = ''
        HOME_DIR=/home/inti/.config/agent-of-empires
        PERSIST_DIR=/persist/home/inti/.config/agent-of-empires
        if [ ! -e "$PERSIST_DIR/config.toml" ]; then
          umount "$HOME_DIR" 2>/dev/null || umount -l "$HOME_DIR" 2>/dev/null || true
          if [ -e "$HOME_DIR/config.toml" ]; then
            echo "aoePersistRescue: seeding $PERSIST_DIR from shadowed $HOME_DIR"
            mkdir -p "$PERSIST_DIR"
            cp -a "$HOME_DIR/." "$PERSIST_DIR/"
            chown -R inti:users "$PERSIST_DIR"
          fi
        fi
        systemctl start 'home-inti-.config-agent\x2dof\x2dempires.mount' 2>/dev/null || mount --bind "$PERSIST_DIR" "$HOME_DIR" 2>/dev/null || true
      '';
      system.activationScripts = {
        "var-lib-private-permissions" = {
          deps = [ "specialfs" ];
          text = ''
            mkdir -p /persist/var/lib/private
            chmod 0700 /persist/var/lib/private
          '';
        };
      }; # hm-activate-inti
      services.openssh.hostKeys = [
        {
          bits = 4096;
          path = "/persist/var/lib/nixos/ssh_host_rsa_key";
          type = "rsa";
        }
        {
          path = "/persist/var/lib/nixos/ssh_host_ed25519_key";
          type = "ed25519";
        }
      ];

      # services.userborn.enable = true;
      # sops.secrets."ssh_host_ed25519_key" = { };
      # sops.secrets."ssh_host_rsa_key" = { };
    })
    # (mkIf (regularSecrets != { } && config.environment.persistence != { }) {
    #   system.activationScripts.setupSecrets.deps = [ "persist-files" ];
    # })
  ];
}
