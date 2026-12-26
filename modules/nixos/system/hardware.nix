{
  lib,
  pkgs,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.hardware;
in
{
  options.modules.hardware = {
    tpm = mkOption {
      type = types.bool;
      default = false;
    };
    btrfs = mkOption {
      type = types.bool;
      default = false;
    };
    earlyoom = mkOption {
      type = types.bool;
      default = false;
    };
    printing = mkOption {
      type = types.bool;
      default = false;
    };
    usbguard = {
      enable = mkOption {
        type = types.bool;
        default = false;
      };
    };
  };
  config = mkMerge [
    (mkIf cfg.printing {
      services.printing.enable = true;
    })
    (mkIf cfg.earlyoom {
      services.earlyoom.enable = true;
      services.earlyoom.enableDebugInfo = false;
      services.earlyoom.enableNotifications = true;
      services.earlyoom.freeMemThreshold = 16;
      services.earlyoom.freeSwapThreshold = 16;
      services.earlyoom.freeMemKillThreshold = 6;
      services.earlyoom.freeSwapKillThreshold = 6;
      services.earlyoom.reportInterval = 10;

      services.earlyoom.extraArgs =
        let
          appsToAvoid = concatStringsSep "|" [
            "Gnome"
            # The rebuild evaluator (9 GB RSS on stellar) was the top victim; -g then killed the whole rebuild.
            "nix"
            #"ghostty"
            "cryptsetup"
            "dbus-daemon"
            "dbus-broker"
            "Xwayland"
            "gpg-agent"
            "plymouthd"
          ];
          appsToPrefer = concatStringsSep "|" [
            "Web Content"
            "Isolated Web Co"
            "electron"
            ".*.exe"
            "java"
            "pipewire(.*)"
            ".librewolf-wrapped"
            "WebExtensions"
            "bees"
            "beesd"
            "beesd@root"
          ];
        in
        [
          "-g"
          "--avoid"
          "'^(${appsToAvoid})$'"
          "--prefer"
          "'^(${appsToPrefer})$'" # TODO: 21423rds
        ];
      services.earlyoom.killHook = pkgs.writeShellScript "earlyoom-kill-hook" ''
        # syntax: sh
        DISPLAY=:0 ${pkgs.libnotify}/bin/notify-send  "Low Memory" "Process $EARLYOOM_NAME ($EARLYOOM_PID) was killed"
        echo "Process $EARLYOOM_NAME ($EARLYOOM_PID) was killed"
      '';

      systemd.services.earlyoom.serviceConfig = {
        DynamicUser = true;
        AmbientCapabilities = "CAP_KILL CAP_IPC_LOCK";
        Nice = -20;
        OOMScoreAdjust = -100;
        ProtectSystem = "strict";
        ProtectHome = true;
        Restart = "always";
        TasksMax = 10;
        MemoryMax = "50M";

        CapabilityBoundingSet = "CAP_KILL CAP_IPC_LOCK";
        PrivateDevices = true;
        ProtectClock = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectControlGroups = true;
        RestrictNamespaces = true;
        RestrictRealtime = true;

        PrivateNetwork = true;
        IPAddressDeny = "any";
        RestrictAddressFamilies = "AF_UNIX";

        SystemCallArchitectures = "native";
        SystemCallFilter = [
          "@system-service"
          "~@resources @privileged"
        ];
      };
      services.systembus-notify.enable = true;
    })

    (mkIf cfg.usbguard.enable (mkMerge [
      {
        services.systembus-notify.enable = true;
        services.udev.packages = [
          pkgs.usbguard-notifier
          pkgs.nrf-udev
        ];
        systemd.user.services.usbguard-notifier.enable = true;
        systemd.packages = [ pkgs.usbguard-notifier ];
        environment.systemPackages = [ pkgs.usbguard-notifier ];

        services.usbguard.enable = true;
        services.usbguard.dbus.enable = true;
        # --- Policy lives in /var/lib/usbguard/rules.conf (ruleFile mode) ---
        # rules stays null so the daemon reads ruleFile instead of an
        # immutable Nix-store policy. Editing the file (then
        # `systemctl restart usbguard`) or `usbguard append-rule` (permanent)
        # changes the live rules with no rebuild. The seed below is written
        # once by activation (marker-gated): keep the marker line, deleting
        # it re-seeds this content on the next rebuild. The directory itself
        # is persisted via modules/nixos/impermanence.nix, so the file
        # survives reboots.
        services.usbguard.rules = null;
        services.usbguard.ruleFile = "/var/lib/usbguard/rules.conf";
        system.activationScripts.usbguardSeedRules.text = ''
          if ! grep -q "my-little-flake usbguard seed" /var/lib/usbguard/rules.conf 2>/dev/null; then
          mkdir -p /var/lib/usbguard
          cat > /var/lib/usbguard/rules.conf <<'USBGUARD_EOF'
          # my-little-flake usbguard seed — this file is authoritative; hand edits allowed (keep this marker line).
          allow id 1d6b:0002 serial "0000:00:0d.0" name "xHCI Host Controller" hash "d3YN7OD60Ggqc9hClW0/al6tlFEshidDnQKzZRRk410=" parent-hash "Y1kBdG1uWQr5CjULQs7uh2F6pHgFb6VDHcWLk83v+tE=" with-interface 09:00:00 with-connect-type ""
          allow id 1d6b:0003 serial "0000:00:0d.0" name "xHCI Host Controller" hash "G+G3Mro8zBWJavFOAQUtoNiOsZSfBCt2XqHfOufYFis=" parent-hash "Y1kBdG1uWQr5CjULQs7uh2F6pHgFb6VDHcWLk83v+tE=" with-interface 09:00:00 with-connect-type ""
          allow id 1d6b:0002 serial "0000:00:14.0" name "xHCI Host Controller" hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" parent-hash "rV9bfLq7c2eA4tYjVjwO4bxhm+y6GgZpl9J60L0fBkY=" with-interface 09:00:00 with-connect-type ""
          allow id 1d6b:0003 serial "0000:00:14.0" name "xHCI Host Controller" hash "E8Zs26CP5+JQoiPVmDSuTb4j11VatW+WHlWxiX8+qJc=" parent-hash "rV9bfLq7c2eA4tYjVjwO4bxhm+y6GgZpl9J60L0fBkY=" with-interface 09:00:00 with-connect-type ""
          allow id 174f:243f serial "200901010001" name "Integrated Camera" hash "MGeIxxlwbJdWR8NJP7qidPqNouM4OVq6r4ExjzFyOoA=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" with-interface { 0e:01:00 0e:02:00 0e:02:00 0e:02:00 0e:02:00 0e:02:00 0e:02:00 0e:02:00 0e:02:00 } with-connect-type "hardwired"
          allow id 1050:0407 serial "" name "YubiKey OTP+FIDO+CCID" hash "Q+A8QQReKclmBSaDIYja0w4Bx6ld2IU6wF7HFKdtJ3Q=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" via-port "3-4" with-interface { 03:01:01 03:00:00 0b:00:00 } with-connect-type "hotplug"
          allow id 1050:0407 serial "" name "YubiKey OTP+FIDO+CCID" hash "Q+A8QQReKclmBSaDIYja0w4Bx6ld2IU6wF7HFKdtJ3Q=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" via-port "3-5" with-interface { 03:01:01 03:00:00 0b:00:00 } with-connect-type "hotplug"
          allow id 06cb:00be serial "4e54d91ae366" name "" hash "YBfVJIS4Nrm7E0hLzvNt/agV9ROs+xPDxZu7Zi23p5I=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" with-interface ff:00:00 with-connect-type "hardwired"
          allow id 8087:0aaa serial "" name "" hash "BpLyFNeiMugqZSYbuMBAIxEhNoXynuj0UMg83HPZkdU=" parent-hash "jEP/6WzviqdJ5VSeTUY8PatCNBKeaREvo2OqdplND/o=" via-port "3-10" with-interface { e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 e0:01:01 } with-connect-type "hardwired"
          # Realtek RTL8812AU USB wifi stick (0bda:8812, client mode via NetworkManager).
          # Deliberately NO hash/parent-hash/via-port: journal proved the same
          # stick re-enumerates with a different hash on the same port
          # (F3Hke4 allowed once, AfeGY3 blocked seconds later), so pinning
          # breaks on every replug. Serial "123456" is generic, but id+name+
          # interface is specific enough for a wifi stick.
          allow id 0bda:8812 serial "123456" name "802.11n NIC" with-interface ff:ff:ff with-connect-type "hotplug"
          allow id 152d:0586 serial "DD0000000000001E" name "External" hash "KoLTEoqNosbifkeHgu8I3ppnCueWQvk3jzmeaVdMtUM=" parent-hash "E8Zs26CP5+JQoiPVmDSuTb4j11VatW+WHlWxiX8+qJc=" via-port "4-5" with-interface { 08:06:50 08:06:62 } with-connect-type "hotplug"
          # Novation LaunchKey Mini MK3 MIDI controller (1235:0102).
          # No via-port/parent-hash: hotplug controller moves between ports.
          allow id 1235:0102 serial "A4X9CUF2126B2C" name "Launchkey Mini MK3" hash "B3MjjRv/wOnXH5EiRqkj1j4reLQUiLgSBS2udR/IsHc=" with-interface { 01:01:00 01:03:00 08:06:50 } with-connect-type "hotplug"
          # Crucial BX500 1TB SSD via JMicron bridge (152d:0578, "External Disk 3.0").
          # Migrated from a temporary runtime allow (Sep-22). Deliberately NO
          # hash/parent-hash/via-port (same lesson as the wifi stick above):
          # the bridge re-enumerates with a fresh device id on every replug
          # and the disk moves between ports. Serial pins it to this disk.
          allow id 152d:0578 serial "222656413617" name "External Disk 3.0" with-interface { 08:06:50 08:06:62 } with-connect-type "hotplug"
          # VIA Labs Type-C hub (2109:0817 USB3 side + 2109:2817 USB2 side).
          # Migrated from a temporary runtime allow (Sep-23, hass). Deliberately
          # id-only: serial is empty so serial-pinning is impossible, and no
          # with-connect-type (devices behind a hub report "unknown", same
          # reason the wifi stick rule above pins "hotplug" explicitly).
          allow id 2109:0817
          allow id 2109:2817
          # Pixel 3a XL (bonito, serial 92PAX020NE) for ROM flashing.
          # Wildcard on the Google vendor id, pinned by serial. The handset
          # presents a DIFFERENT pid depending on mode, and enumerating them
          # one by one loses the race: 4ee7 adb, 4ee0 bootloader fastboot,
          # d001 fastbootd (userspace). A per-pid rule meant the phone got
          # blocked the moment it switched modes mid-flash. Vendor+serial
          # covers every mode of THIS handset and nothing else.
          # Deliberately NO hash/parent-hash/via-port: it re-enumerates with a
          # fresh hash on every replug, so pinning breaks each time (same
          # lesson as the wifi stick and disk rules above).
          allow id 18d1:* serial "92PAX020NE" with-connect-type "hotplug"
          USBGUARD_EOF
          chmod 0600 /var/lib/usbguard/rules.conf
          fi
        '';
        services.usbguard.restoreControllerDeviceState = true;
        services.usbguard.IPCAllowedGroups = [ "@wheel" ];
        services.usbguard.IPCAllowedUsers = [
          "root"
          "inti"
        ];
        services.usbguard.deviceRulesWithPort = false;

        # Disable USB autosuspend for devices that must never suspend
        # (second layer behind the TLP USB_DENYLIST in power.nix — belt +
        # suspenders, do NOT remove either side):
        #   0bda:8812 — Realtek RTL8812AU wifi (power-drop flapping on
        #     replug, see my-little-flake-k0m).
        #   06cb:00be — Synaptics fingerprint reader (tudor capture
        #     0x800703e3 + libusb TIMEOUT, see my-little-flake-5ux).
        #   1050:0407 — YubiKey OTP+FIDO+CCID (must stay awake for
        #     auth-touch, see my-little-flake-bhy).
        services.udev.extraRules = ''
          ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0bda", ATTR{idProduct}=="8812", ATTR{power/autosuspend}="-1", ATTR{power/control}="on"
          ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="06cb", ATTR{idProduct}=="00be", ATTR{power/autosuspend}="-1", ATTR{power/control}="on"
          ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="1050", ATTR{idProduct}=="0407", ATTR{power/autosuspend}="-1", ATTR{power/control}="on"
        '';

        # /var/lib/usbguard (the authoritative policy dir) is persisted
        # globally via modules/nixos/impermanence.nix — nothing to add here.
      }
    ]))
    (mkIf cfg.tpm {
      security.tpm2.enable = true;
      # security.tpm2.pkcs11.enable = true; # expose /run/current-system/sw/lib/libtpm2_pkcs11.so
      # security.tpm2.pkcs11.package = pkgs.tpm2-pkcs11-esapi;
      security.tpm2.tctiEnvironment.enable = true; # TPM2TOOLS_TCTI and TPM2_PKCS11_TCTI env variables
      # security.tpm2.abrmd.enable = true;
      security.tpm2.applyUdevRules = true;
      boot.initrd.systemd.tpm2.enable = true;
      systemd.tpm2.pcrphases.enable = true;

      users.users.inti.extraGroups = [ "tss" ]; # tss group has access to TPM devices
    })
    (mkIf cfg.btrfs {
      services.btrfs.autoScrub.enable = true;
      services.btrfs.autoScrub.interval = "weekly";
      services.btrfs.autoScrub.fileSystems = [ "/" ];

      services.beesd.filesystems."root".spec = "UUID=ea6cc936-94ff-4461-a160-8790ebc15b6f";
      services.beesd.filesystems."root".workDir = "/.beeshome";
      services.beesd.filesystems."root".hashTableSizeMB = 64; # 2048;
      services.beesd.filesystems."root".verbosity = "info"; # crit
      # tuned for laptop desktop responsiveness (bees throttles when loadavg > target)
      services.beesd.filesystems."root".extraOptions = [
        "--loadavg-target"
        "2.0"
      ];

      systemd.services."beesd@root" = {
        serviceConfig = {
          Nice = 19;
          IOSchedulingClass = "idle";
        };
      };
      # services.btrbk.instances."home" = {
      #   onCalendar = "hourly";
      #   settings.stream_compress = "zstd"; # "lz4";
      #   settings.snapshot_preserve = "6h 7d 4w 12m";
      #   settings.snapshot_preserve_min = "3d";
      #   settings.target_preserve = "6h 7d 4w 12m";
      #   settings.volume."/".snapshot_dir = "/.snapshots";
      #   settings.volume."/".subvolume = "@HOME";
      # };
      # systemd.tmpfiles.rules = [ "d /.snapshots 0755 root root" "d /home/.snapshots 0700 root root" ]; # Btrbk snapshot directories

      services.snapper.cleanupInterval = "1d";

      services.snapper.configs.home.ALLOW_GROUPS = [ "wheel" ];
      services.snapper.configs.home.ALLOW_USERS = [ "inti" ];
      services.snapper.configs.home.FSTYPE = "btrfs";
      services.snapper.configs.home.SUBVOLUME = "/home";
      services.snapper.configs.home.TIMELINE_CLEANUP = true;
      services.snapper.configs.home.TIMELINE_CREATE = true;
      services.snapper.configs.home.TIMELINE_LIMIT_DAILY = 10;
      services.snapper.configs.home.TIMELINE_LIMIT_HOURLY = 10;
      services.snapper.configs.home.TIMELINE_LIMIT_MONTHLY = 10;
      services.snapper.configs.home.TIMELINE_LIMIT_QUARTERLY = 10;
      # services.snapper.configs.home.TIMELINE_LIMIT_WEEKLY = 3;
      services.snapper.configs.home.TIMELINE_LIMIT_YEARLY = 10;
      # services.snapper.filters = true;

      # /persist (@PERSIST) is a separate subvolume, so the `home` snapshots above
      # skip every bind-mounted secret (sops age keys, .Secret, .DecSync).
      # Short retention on purpose: the pool is fully allocated and snapshots pin
      # extents of anything that churns under /persist.
      services.snapper.configs.persist = {
        ALLOW_GROUPS = [ "wheel" ];
        ALLOW_USERS = [ "inti" ];
        FSTYPE = "btrfs";
        SUBVOLUME = "/persist";
        TIMELINE_CLEANUP = true;
        TIMELINE_CREATE = true;
        TIMELINE_LIMIT_HOURLY = 4;
        TIMELINE_LIMIT_DAILY = 4;
        TIMELINE_LIMIT_WEEKLY = 2;
        TIMELINE_LIMIT_MONTHLY = 2;
        TIMELINE_LIMIT_QUARTERLY = 0;
        TIMELINE_LIMIT_YEARLY = 0;
      };
      # snapper needs <subvolume>/.snapshots to be a subvolume; `v` makes one on btrfs.
      systemd.tmpfiles.rules = [ "v /persist/.snapshots 0700 root root" ];
      services.snapper.persistentTimer = true;
      services.snapper.snapshotInterval = "hourly";
      systemd.timers.snapper-timeline.timerConfig.RandomizedDelaySec = "20m";
      services.snapper.snapshotRootOnBoot = true;

      # zramSwap = {
      #   enable = true;
      #   priority = 100;
      #   algorithm = "lz4";
      #   memoryPercent = 100;
      # };
      # Declarative: these were live-only cmdline params (zstd/50%/90%/shrinker)
      # invisible in the flake. Compressor+pool in boot.zswap; threshold/shrinker
      # via kernelParams (no option). 50% of 16GiB RAM = 8GiB pool cap.
      boot.zswap.enable = true;
      boot.zswap.compressor = "zstd";
      boot.zswap.maxPoolPercent = 50;
      boot.zswap.acceptThresholdPercent = 90;
      boot.kernelParams = [
        "zswap.shrinker_enabled=1"
      ];

      boot.tmp.useZram = true;

      services.fstrim.enable = true;
      services.smartd.notifications.systembus-notify.enable = true;
      services.smartd.enable = true;
      services.smartd.devices = [ { device = "/dev/nvme0n1"; } ];
      services.udisks2.enable = true;
      services.devmon.enable = true;
      services.gvfs.enable = true;

      environment.persistence."/persist" = {
        directories = [
          "/var/lib/btrfs"
          #"/var/lib/clamav"
          #"/var/lib/flatpak"
          "/var/lib/fwupd"
          #"/var/lib/gitea-runner"
          "/var/lib/lastlog"
          #config.services.beesd.filesystems."root".workDir

        ];
        files = [
          #"/var/lib/logrotate.status"  -- moved to logrotate config to avoid ProtectSystem=full conflict
        ];
      };
    })
  ];
}
