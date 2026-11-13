{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.modules.system;
in
{
  /*
    imports = [

    ];
  */
  options.modules.system = {
    ssh = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    cleanup = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    autoupdate = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    hardening = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    # av = lib.mkOption {
    #   type = lib.types.bool;
    #   default = false;
    # };
    docs = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    vmtest = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    shell = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    # Desktop/laptop-shaped config: MOTD, fwupd, bluetooth, xdg portal
    # paths, android-tools, and the Realtek/Intel wifi hardware workarounds.
    # Gated because the ungated block below is shared by EVERY host, so
    # headless boxes (pluto) inherited all of it. On a headless host rust-motd
    # built for aarch64 from source under qemu-user and cost ~5h with no
    # console to show the MOTD on (my-little-flake-1c8o).
    desktop = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    info = {
      platform = lib.mkOption {
        type = lib.types.str;
        default = "x86_64-linux";
      };
      hostname = lib.mkOption {
        type = lib.types.str;
      };
      user = lib.mkOption {
        type = lib.types.str;
        default = "inti";
      };
      flakePath = lib.mkOption {
        type = lib.types.str;
        default = "/home/inti/my-little-flake";
      };
    };
  };
  config = lib.mkMerge [
    {
      nixpkgs.hostPlatform.system = cfg.info.platform;
      networking.hostName = cfg.info.hostname;
      time.timeZone = "Europe/Madrid";
      i18n.defaultLocale = "es_ES.UTF-8";

      # android-tools is phone pairing — desktop only. Appended as a list
      # because `lib.optional` inside the list yields a nested list, which
      # `environment.systemPackages` (type `package`) rejects.
      environment.systemPackages = [
        pkgs.wget
        pkgs.git
        pkgs.nano
        pkgs.openssl
        pkgs.git-crypt
        pkgs.net-tools
        pkgs.nix-converter
        pkgs.nurl
        pkgs.figlet
        pkgs.nix-tree
        pkgs.tree
        pkgs.nixd
      ]
      ++ lib.optionals cfg.desktop [ pkgs.android-tools ];

      # Desktop/laptop-only (1c8o): a headless host has no portal or .desktop
      # consumers, but still linked both into /run/current-system/sw.
      environment.pathsToLink = lib.mkIf cfg.desktop [
        "/share/xdg-desktop-portal"
        "/share/applications"
      ];

      boot.plymouth.enable = lib.mkForce false; # mkForce: hosts/stellar/configuration.nix sets true; keep splash off for faster boot
      # fwupd flashes laptop firmware over UEFI capsule; a Pi has no capsules
      # to update, and the daemon is pure overhead there (1c8o).
      services.fwupd = lib.mkIf cfg.desktop {
        enable = true;
        daemonSettings.EspLocation = config.boot.loader.efi.efiSysMountPoint;
      };
      boot.crashDump.enable = false; # Set to true to re-enable crash dump collection
      services.journald.settings.Journal = {
        SystemMaxUse = "100M";
        RuntimeMaxUse = "50M";
        SystemMaxFileSize = "50M";
      };
      # Bluetooth radios belong to the laptop's desktop session (1c8o).
      hardware.bluetooth.enable = lib.mkIf cfg.desktop true;
      # Battery saver: radio available on demand, not powered at boot.
      hardware.bluetooth.powerOnBoot = lib.mkIf cfg.desktop false;

      # WiFi audit toolkit (desktop/laptop only): aircrack-ng, wifite2,
      # airgeddon and friends, plus the monitor-mode helper for the USB
      # RTL8812AU stick. The tools are inert until someone runs them as
      # root; the helper only ever touches the USB adapter, never the
      # internal radio. The "wireless-audit" specialisation it builds runs
      # the same toolkit on a kernel that can load the out-of-tree driver
      # (monitor mode + injection) - the in-kernel rtw88 driver has no
      # monitor mode at all.
      modules.wireless-audit.enable = lib.mkIf cfg.desktop true;

      systemd.settings.Manager = {
        DefaultLimitNOFILE = "1024:1048576";
      };

      # rust-motd prints to an interactive console. On a headless host nothing
      # ever displayed it, yet `enable = true` alone dragged a full Rust build
      # into the closure — emulated from source on aarch64 it cost ~5h (1c8o).
      # Gating `enable` is sufficient: settings without it have no effect.
      users.motd = lib.mkIf cfg.desktop (lib.mkForce "");
      users.motdFile = lib.mkIf cfg.desktop (lib.mkForce null);

      programs.rust-motd.enable = lib.mkIf cfg.desktop true;
      programs.rust-motd.settings = {
        banner = {
          color = "light_magenta";
          command = ''
            cat ${../Fonts/banner.txt}
            systemctl --failed --legend false --no-pager
          '';
        };

        # cg_stats = {
        #   state_file = "cg_stats.toml";
        #   threshold = 0.01;
        # };
        /*
          docker = {
            "/nginx-nginx-1" = "Nginx";
          };
          docker_compose = {
            "~/code/rust_motd/../rust_motd" = "Rust Motd";
          };
        */
        /*
          fail_2_ban = {
            jails = [
              "sshd"
            ];
          };
        */
        filesystems = {
          root = "/";
        };
        memory = {
          swap_pos = "beside";
        };
        # load_avg = {
        #   format = "Load (1, 5, 15 min.): {one:.02}, {five:.02}, {fifteen:.02}";
        # };
        global = {
          progress_empty_character = "=";
          progress_full_character = "=";
          progress_prefix = "[";
          progress_suffix = "]";
          time_format = "%Y-%m-%d %H:%M:%S %Z";
        };
        last_login = {
          inti = 2;
        };
        last_run = {
          nixos-upgrade = 1;
        };

        service_status = {
          # Accounts = "accounts-daemon";
          # Cron = "cronie";
          # Beesd = "beesd@root";
          # Tailscale = "tailscaled";
          Auto-Upgrade = "nixos-upgrade";
        };
        #user-service-status = {
        #  Syncthing = "syncthing";
        #};
        /*
          ssl_certificates = {
            sort_method = "alphabetical";
            certs = {
              "example.com" = "./cert.pem";
            };
          };
        */
        uptime = {
          prefix = "Up";

        };
        /*
          weather = {
            loc = "Toronto,Canada";
          };
        */
      };
      #programs.rust-motd.refreshInterval
      #programs.rust-motd.order = lib.mkAfter [''']
      #programs.rust-motd.enableMotdInSSHD

      # Enable networking
      networking.networkmanager.enable = true;
      networking.networkmanager.ethernet.macAddress = "random";
      networking.networkmanager.wifi.macAddress = "random";
      # Single wifi-powersave source of truth (battery-profiles todo 6):
      # NM owns it (per-connection default wifi.powersave=3/enable via the
      # NixOS option — NOT the [device-*] key that NM 1.58 rejects, see the
      # rtw88 note below). TLP WIFI_PWR_* is off in power.nix and the
      # iwlwifi modprobe line stays commented — never stack more than one.
      # Battery-only: headless hosts have no radio to save (1c8o).
      networking.networkmanager.wifi.powersave = lib.mkIf cfg.desktop true;
      # Persist wifi credentials across impermanence reboots (internal + USB adapters).
      environment.persistence."/persist".directories = lib.optionals config.modules.impermanence.enable [
        "/etc/NetworkManager/system-connections"
      ];

      # Disable MAC randomisation on the Realtek RTL8812AU USB wifi stick
      # (driver: rtw88_8812au) — the rtw88 driver lacks MAC-spoof support, so
      # scanning with a random MAC breaks it; scan with the real address.
      # NOTE (my-little-flake-0vo): [device-*] only accepts device keys
      # (match-device, wifi.scan-rand-mac-address, wifi.backend, ...).
      # wifi.cloned-mac-address and wifi.powersave are per-CONNECTION keys
      # (nm-settings: both live under 802-11-wireless; cloned-mac defaults
      # to "preserve" anyway) and NM 1.58 logs them as "unknown key" here.
      # Cloned-mac preserve intent lives on the failover "Eventos" profile
      # (802-11-wireless.cloned-mac-address=preserve), not in this file.
      # See my-little-flake-k0m.
      # `environment.etc.<name>` is a submodule, and the whole entry is
      # gated with mkIf — which is what nixpkgs itself does (see
      # config/console.nix, security/tpm2.nix). Gating the `text` VALUE
      # instead leaves the submodule defined but EMPTY, and the etc
      # generator then reads `source`, which has no value:
      #   "The option `environment.etc."NetworkManager/conf.d/20-rtw88-
      #    no-mac-randomize.conf".source' was accessed but has no value
      #    defined."
      # That broke every headless/VM configuration, i.e. `nix flake check`
      # failed (pre-existing since 559e462b; the same failure is present
      # without the wifi-audit changes).
      environment.etc."NetworkManager/conf.d/20-rtw88-no-mac-randomize.conf" = lib.mkIf cfg.desktop {
        text = ''
          [device-rtw88-usb]
          match-device=driver:rtw88_8812au
          wifi.scan-rand-mac-address=no
        '';
      };
      # Keep BOTH radios usable at once (internal wlp0s20f3 + USB
      # RTL8812AU wlp0s20f0u5 via rtw88_8812au). Upstream's shared
      # wpa_supplicant instance is needed for concurrent NM use (per-interface
      # mode would break D-Bus with >1 iface). The upstream udev rule
      # (99-local: add|remove wlan -> try-restart wpa_supplicant) is still
      # needed for internal hotplug but must NOT fire for the USB stick —
      # every RTL8812AU reflap restarted the shared supplicant and dropped
      # internal (my-little-flake-avye). Same-file GOTO skips the upstream
      # line for the stick, matched two ways: DEVPATH glob (kernel-supplied,
      # present on BOTH add and remove — the remove half is what kills us,
      # since the USB parent is already gone from sysfs by then) plus
      # parent-id ATTRS (belt and braces for the add half). lesson 16:32:
      # ATTRS alone still restarted on every remove; ENV{ID_BUS} alone never
      # fired at all (set later in chain). Internal PCI has neither marker,
      # so its hotplug behavior is unchanged. NOTE: the DEVPATH line
      # intentionally skips the restart for ANY USB wlan, not just this
      # stick — shared-supplicant protection beats per-device precision
      # (Gate-1 oracle sign-off 2026-09-23). The USB "Eventos" failover
      # preserve (manual connect, no default-route steal).
      services.udev.extraRules = lib.mkIf cfg.desktop (
        lib.mkMerge [
          (lib.mkBefore ''
            ACTION=="add|remove", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", ENV{DEVPATH}=="*/usb[0-9]/*", GOTO="skip_usb_wlan_restart"
            ACTION=="add|remove", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", ATTRS{idVendor}=="0bda", ATTRS{idProduct}=="8812", GOTO="skip_usb_wlan_restart"
          '')
          (lib.mkAfter ''
            LABEL="skip_usb_wlan_restart"
          '')
        ]
      );
      # NOTE: if the USB wifi profile ("Eventos") is ever recreated imperatively,
      # it must use 802-11-wireless.cloned-mac-address=preserve and
      # connection.autoconnect=no (or priority -100) so it never steals the
      # default route from the internal radio wlp0s20f3.
      /*
        services.dnsmasq = {
          enable = true;
          resolveLocalQueries = true;
          settings = {
            server = [
              "1.1.1.1"
              "1.0.0.1"
              "8.8.8.8"
              "8.8.4.4"
            ];
          };
        };
      */
      networking.firewall.enable = true;
      services.stubby.enable = true;
      services.stubby.settings = pkgs.stubby.passthru.settingsExample // {
        upstream_recursive_servers = [
          {
            address_data = "9.9.9.11";
            tls_auth_name = "tls://dns11.quad9.net";
            tls_pubkey_pinset = [
              {
                digest = "sha256";
                value = "i2kObfz0qIKCGNWt7MjBUeSrh0Dyjb0/zWINImZES+I=";
              }
            ];
          }
          {
            address_data = "149.112.112.11";
            tls_auth_name = "tls://dns11.quad9.net";
            tls_pubkey_pinset = [
              {
                digest = "sha256";
                value = "i2kObfz0qIKCGNWt7MjBUeSrh0Dyjb0/zWINImZES+I=";
              }
            ];
          }
        ];
      };
    }
    (lib.mkIf cfg.shell {
      users.defaultUserShell = pkgs.bash;
      #programs.zoxide.enableZshIntegration = true;
      environment.shells = [ pkgs.bash ];
      environment.pathsToLink = [
        "/share/bash"
      ];
      programs.bash = {
        shellAliases = {
          la = "ls -la";
          nano = "micro";
        };
        enableLsColors = true;
        shellInit = ''
          			export EDITOR=micro
                	'';
      };
      programs.command-not-found.enable = false;
      programs.bash.interactiveShellInit = ''
        source ${pkgs.nix-index}/etc/profile.d/command-not-found.sh
      '';
    })
    (lib.mkIf cfg.docs {
      environment.systemPackages = [
        pkgs.man-pages
        pkgs.man-pages-posix
        # pkgs.cheat
        # pkgs.cht-sh
        # pkgs.navi
      ];
      # Off: NixOS options-doc eval + manual build is pure rebuild cost; use search.nixos.org.
      documentation.nixos.enable = false;
      # HM options-doc eval + manpage build: same reasoning.
      home-manager.sharedModules = [
        {
          manual.manpages.enable = false;
          manual.html.enable = false;
          manual.json.enable = false;
        }
      ];
      documentation.dev.enable = true;
      documentation.man.enable = true;
      documentation.man.man-db.enable = true;
      documentation.man.cache.enable = true;
      documentation.man.generateCaches = true;
      documentation.man.cache.generateAtRuntime = true;
    })
    (lib.mkIf cfg.vmtest {
      # users.users.nixosvmtest.isSystemUser = true;
      # users.users.nixosvmtest.initialPassword = "hellohowareyou?";
      # users.groups.nixosvmtest = { };
      # users.users.nixosvmtest.group = "nixosvmtest";

      # sops.secrets."encryption/stellar" = { };
      #'.#nixosConfigurations.mymachine.config.system.build.vmWithDisko'
      /*
        boot.initrd.network.ssh = {
          enable = true;
          port = 2222;
          shell = "/bin/cryptsetup-askpass";
          authorizedKeys = [
            "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC4OqADgjR4tD/2BFBTfhoi8AchffLyayrr0X5FSKC00ONzNpYeynuw9+bVbZ5a+O1EI3PPyCXKlmC4U3ZGl/jJWauhyXvT0068LC+hVwJfBwrHNbaq9b1Urgz2Mcv2tX9jbpi0hnxHwCQDTNtXptgxDvSLdz86gc6cBg48Y0cntSeNbHbvWFrcZ0iXUJYMpSVHNKPyR25r7SeNtXFvXzPTjPq/+wGsfnhXqbNDwec41zMsc4TBxHVKELFa1AaQF4QQ2SPQsWLSJ151EkybM4OfBxLulgqCzBYkHfjlqWuQqCwN9DOgFimoFLWJT9f8PUOHsu8q0ryTx7viyiFXK51enMGvthP4uRLWn6WdDb7zhe48HGbkWkVXETx78u5bL7hyIlMu9L3AB8gWKI7BYD+FrUyZkasK/e+JO0ECoil4c6jasqInvLVcyQY0loVyppL89CGTZZfTreZLv4Tt6rFuF9sBQ/FqDuA2L2wRgPZKRj1HiO3pppiAKuu5EG2Faotoi49WqM+RJD6O1RG7jWjCYKHB8TfiqrObJt9YRjYBctbWlNzZQs6oC1hKsLkfx1fjSA8PLDevPvK5jPgU6cUEFK22GouVxbdp8ZicTsi7AK6xGxJ2uENPAMFIuh6tqU6u9nI7mceK0vv343Y3pvvc0MawH/nS4+kIG57lL8hnNQ== cardno:19_271_673"
          ];
          hostKeys = [
            /boot/ssh_host_initrd_ed25519_key
            /boot/ssh_host_initrd_rsa_key
          ];
        };
      */

      /*
        boot.initrd.secrets = lib.mkForce {
          "/etc/secret" = /etc/secret;
        };
      */

      # virtualisation = {
      #   vmVariantWithDisko = {
      #     virtualisation.fileSystems."/persist".neededForBoot = lib.mkForce true;
      #     virtualisation.disko.devices.disk.nvme-crypt.imageSize = "10GB";
      #     virtualisation.disko.memSize = 2048;
      #     virtualisation.cores = 3;
      #     virtualisation.boot.initrd.secrets = lib.mkForce {
      #       "/etc/secret" = /etc/secret;
      #     };
      #     /*
      #       fileSystems."/persist".neededForBoot = neededForBoot true;
      #       disko.devices.disk.nvme.content.partitions.luks.content.passwordFile =
      #       lib.mkForce
      #         config.sops.secrets."encryption/stellar".path;
      #     */
      #     #memorySize = 2048;

      #     #diskImage = lib.mkOverride 10 null;
      #   };
      # };
    })
    (lib.mkIf cfg.ssh {
      services.openssh = {
        enable = true;
        ports = [ 3370 ];
        openFirewall = true;
        settings.PasswordAuthentication = false;
        settings.challengeResponseAuthentication = false;
        extraConfig = ''
          # syntax: sh
          AllowTcpForwarding no
          X11Forwarding no
          AllowAgentForwarding no
          AllowStreamLocalForwarding no
          AuthenticationMethods publickey
          X11UseLocalhost no
          StreamLocalBindUnlink no
        '';
      };
    })
    (lib.mkIf cfg.cleanup {
      # Single gc story: nh.clean is the primary cleaner when enabled
      # (see modules/nixos/system/frameworks.nix); nix.gc is only a
      # fallback when nh.clean is off. Do NOT re-add a second nix.gc
      # or system.autoUpgrade elsewhere (hosts/common/global/cleanup.nix
      # was merged here and is now a deprecated stub).
      nix = lib.mkIf (!config.programs.nh.clean.enable) {
        gc.automatic = true;
        gc.dates = "daily";
        gc.options = "--delete-older-than 2d";
        extraOptions = ''
          min-free = ${toString (512 * 1024 * 1024)}
          max-free = ${toString (5120 * 1024 * 1024)}
        '';
      };
      systemd.services.clear-log = {
        description = "Clear >1 month-old logs every week";
        serviceConfig.Type = "oneshot";
        serviceConfig.ExecStart = "${pkgs.systemd}/bin/journalctl --vacuum-time=30d";
      };
      systemd.timers.clear-log = {
        wantedBy = [ "timers.target" ];
        partOf = [ "clear-log.service" ];
        timerConfig.OnCalendar = "weekly UTC";
      };
    })
    (lib.mkIf cfg.autoupdate (
      let
        flakeGitSync = pkgs.writeShellApplication {
          name = "flake-git-sync";
          runtimeInputs = [
            pkgs.git
            pkgs.openssh
          ];
          text = ''
            set -euo pipefail
            export GIT_SSH_COMMAND="ssh -F /home/inti/.ssh/config -i /home/inti/.ssh/id_git_sync -o StrictHostKeyChecking=yes -o IdentitiesOnly=yes -o BatchMode=yes"
            cd /home/inti/my-little-flake
            branch="$(git rev-parse --abbrev-ref HEAD)"
            if [ "$branch" != "dev" ]; then
              echo "flake-git-sync: HEAD is on '$branch', not 'dev'; aborting" >&2
              exit 1
            fi
            if ! git diff --cached --quiet; then
              echo "flake-git-sync: staged changes present; aborting" >&2
              exit 1
            fi
            git checkout -q dev
            git fetch -q origin
            git merge -q --ff-only origin/dev
            if git diff HEAD -- . ':!secrets/**' ':!secretdir/**' ':!*.key' | grep -E -q 'age1|-----BEGIN .*PRIVATE|github_pat_|AKIA'; then
              echo "flake-git-sync: secret pattern detected in pending diff; aborting" >&2
              exit 1
            fi
            if git diff HEAD --quiet; then
              exit 0
            fi
            git -c user.name="flake-git-sync" -c user.email="flake-git-sync@stellar" add -u
            git -c user.name="flake-git-sync" -c user.email="flake-git-sync@stellar" commit -q -m "git-sync: auto-commit $(date -u +%FT%TZ)"
            git push -q origin dev
          '';
        };
      in
      {
        system.autoUpgrade = {
          enable = true;
          flake = "git+ssh://git@git.disroot.org/me/my-little-flake.git?ref=dev#stellar";
          flags = [
            "--print-build-logs"
          ];
          dates = "weekly";
          randomizedDelaySec = "45min";
          persistent = true;
          operation = "switch";
          allowReboot = false;
          upgrade = false;
        };

        sops.secrets."git-sync/root-deploy-key" = {
          owner = "root";
          mode = "0600";
          path = "/root/.ssh/id_ed25519";
        };

        programs.ssh.knownHosts."git.disroot.org" = {
          publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBl6QhMLV//e4QkBnkk8eyFbL1B0CTrJ1HiTaqncGSv1";
        };

        sops.secrets."git-sync/inti-push-key" = {
          owner = "inti";
          neededForUsers = true;
          path = "/home/inti/.ssh/id_git_sync";
        };

        systemd.services.flake-git-sync = {
          description = "Auto-commit tracked changes on dev and push to origin";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          # Best-effort documentation only: clock separation (Sun 20:00 UTC =
          # Sun 22:00 CEST vs Mon 00:00 Madrid + jitter) is the real ordering
          # mechanism.
          before = [ "nixos-upgrade.service" ];
          serviceConfig = {
            Type = "oneshot";
            User = "inti";
            ExecStart = "${flakeGitSync}/bin/flake-git-sync";
          };
          environment = {
            GIT_SSH_COMMAND = "ssh -F /home/inti/.ssh/config -i /home/inti/.ssh/id_git_sync -o StrictHostKeyChecking=yes -o IdentitiesOnly=yes -o BatchMode=yes";
          };
        };

        systemd.timers.flake-git-sync = {
          description = "Auto-commit tracked changes on dev and push to origin (weekly, ahead of nixos-upgrade)";
          wantedBy = [ "timers.target" ];
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          # Best-effort documentation only: systemd Before= does not order
          # timers firing hours apart; clock separation is the real mechanism.
          before = [ "nixos-upgrade.service" ];
          timerConfig.OnCalendar = "Sun *-*-* 20:00:00 UTC";
          timerConfig.Persistent = true;
        };
      }
    ))
    (lib.mkIf cfg.hardening {
      # boot.kernelPackages = pkgs.linuxPackages_hardened;
      boot.kernelModules = [ "tcp_bbr" ];
      boot.kernel.sysctl = {
        "kernel.sysrq" = 1;
        "net.ipv4.icmp_echo_ignore_broadcasts" = 0;
        "net.ipv4.icmp_ignore_bogus_error_responses" = 0;
        "net.ipv4.conf.default.rp_filter" = 1;
        "net.ipv4.conf.all.rp_filter" = 1;
        "net.ipv4.tcp_syncookies" = 1;
        "net.ipv4.conf.all.accept_redirects" = 0;
        "net.ipv4.conf.default.accept_redirects" = 0;
        "net.ipv4.conf.all.secure_redirects" = 0;
        "net.ipv4.conf.default.secure_redirects" = 0;
        "net.ipv6.conf.all.accept_redirects" = 0;
        "net.ipv6.conf.default.accept_redirects" = 0;
        "net.ipv4.conf.all.send_redirects" = 0;
        "net.ipv4.conf.all.accept_source_route" = 0;
        "net.ipv6.conf.all.accept_source_route" = 0;
        "net.ipv4.tcp_rfc1337" = 1;
        "net.ipv4.tcp_fastopen" = 3;
        "net.ipv4.tcp_congestion_control" = "bbr";
        "net.core.default_qdisc" = "cake";

        "fs.file-max" = 100000;
        "fs.inotify.max_user_instances" = 8192;
        "fs.inotify.max_user_watches" = 524288;
        "kern.maxproc" = 65536;
        "kernel.pid_max" = 4194303; # 64-bit max
        "net.core.rmem_max" = 4194304;
        "net.core.wmem_max" = 1048576;
      };
    })
    {
      environment.persistence."/persist" = {
        directories = [

        ];
        files = [

        ];
      };
    }
  ];
}
