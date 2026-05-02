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
    av = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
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
    emergency = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
    info = {
      hostname = lib.mkOption {
        type = lib.types.str;
      };
      user = lib.mkOption {
        type = lib.types.str;
        default = "egor";
      };
      flakePath = lib.mkOption {
        type = lib.types.str;
        default = "/home/egor/my-little-flake";
      };
    };

  };
  config = lib.mkMerge [
    {
      nixpkgs.hostPlatform = "x86_64-linux";
      networking.hostName = cfg.info.hostname;
      time.timeZone = "Europe/Madrid";
      i18n.defaultLocale = "es_ES.UTF-8";

      system.etc.overlay.enable = true;
      system.etc.overlay.mutable = true;
      services.userborn = {
        enable = true;
        passwordFilesLocation = "/var/lib/nixos/userborn";
      };
      system.activationScripts.setupSecrets.text = ''
        # Following line should allow us to avoid a logout/login cycle
           /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
      '';

      users.users."inti" = {
        homeMode = "755";
        uid = 1001;
        isNormalUser = true;
        description = "inti";
        extraGroups = [
          "networkmanager"
          "wheel"
          "libvirtd"
        ];
        shell = pkgs.bash;
        ignoreShellProgramCheck = true;
        packages = with pkgs; [ ];
        openssh.authorizedKeys.keys = [
          "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC4OqADgjR4tD/2BFBTfhoi8AchffLyayrr0X5FSKC00ONzNpYeynuw9+bVbZ5a+O1EI3PPyCXKlmC4U3ZGl/jJWauhyXvT0068LC+hVwJfBwrHNbaq9b1Urgz2Mcv2tX9jbpi0hnxHwCQDTNtXptgxDvSLdz86gc6cBg48Y0cntSeNbHbvWFrcZ0iXUJYMpSVHNKPyR25r7SeNtXFvXzPTjPq/+wGsfnhXqbNDwec41zMsc4TBxHVKELFa1AaQF4QQ2SPQsWLSJ151EkybM4OfBxLulgqCzBYkHfjlqWuQqCwN9DOgFimoFLWJT9f8PUOHsu8q0ryTx7viyiFXK51enMGvthP4uRLWn6WdDb7zhe48HGbkWkVXETx78u5bL7hyIlMu9L3AB8gWKI7BYD+FrUyZkasK/e+JO0ECoil4c6jasqInvLVcyQY0loVyppL89CGTZZfTreZLv4Tt6rFuF9sBQ/FqDuA2L2wRgPZKRj1HiO3pppiAKuu5EG2Faotoi49WqM+RJD6O1RG7jWjCYKHB8TfiqrObJt9YRjYBctbWlNzZQs6oC1hKsLkfx1fjSA8PLDevPvK5jPgU6cUEFK22GouVxbdp8ZicTsi7AK6xGxJ2uENPAMFIuh6tqU6u9nI7mceK0vv343Y3pvvc0MawH/nS4+kIG57lL8hnNQ== cardno:19_271_673"
        ];
        hashedPasswordFile = config.sops.secrets."users/egor/password".path;
      };
      systemd.tmpfiles.settings."some-service" = {
        "/var/cache/some-service".d = {
          mode = "0750";
          user = "some-user";
          group = "some-group";
        };
      };
      environment.systemPackages = [
        pkgs.wget
        pkgs.git
        pkgs.nano
        pkgs.openssl
        pkgs.git-crypt
        pkgs.android-tools
        pkgs.net-tools
        pkgs.nix-converter
      ];

      environment.pathsToLink = [
        "/share/xdg-desktop-portal"
        "/share/applications"
      ];

      boot.plymouth.enable = true;
      #boot.plymouth.tpm2-totp.enable = true;
      #services.devmon.enable = true;
      #services.tuned.enable = lib.mkDefault true;
      services.fwupd = {
        enable = true;
        daemonSettings.EspLocation = config.boot.loader.efi.efiSysMountPoint;
      };
      boot.crashDump.enable = true;
      services.journald.extraConfig = ''
        SystemMaxUse=100M
        RuntimeMaxUse=50M
        SystemMaxFileSize=50M
      '';
      hardware.bluetooth.enable = true;
      hardware.bluetooth.powerOnBoot = true;
      hardware.bluetooth.settings.General."Experimental" = true;

      users.motd = lib.mkForce "";
      users.motdFile = lib.mkForce null;
      programs.rust-motd.enable = true;
      programs.rust-motd.settings = {
        banner = {
          color = "light_magenta";
          command = ''
            echo '  [===================================================================]  '
            echo '  ||            _\   \/_/\__                                         ||  '
            echo '  ||          __\       \/_/\                                        ||  '
            echo '  ||          \   __    __ \ \           Welcome..                   ||  '
            echo '  ||        __\  \_\   \_\ \ \   __                                  ||  '
            echo '  ||       /_/\\   __   __  \ \_/_/\                                 ||  '
            echo '  ||       \_\/_\__\/\__\/\__\/_\_\/                                 ||  '
            echo '  ||          \_\/_/\       /_\_\/                                   ||  '
            echo '  [===================================================================]  '

          '';
        };
        cg_stats = {
          state_file = "cg_stats.toml";
          threshold = 0.01;
        };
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
        load_avg = {
          format = "Load (1, 5, 15 min.): {one:.02}, {five:.02}, {fifteen:.02}";
        };
        global = {
          progress_empty_character = "=";
          progress_full_character = "=";
          progress_prefix = "[";
          progress_suffix = "]";
          time_format = "%Y-%m-%d %H:%M:%S %Z";
        };
        last_login = {
          egor = 2;
        };
        last_run = {
        };

        service_status = {
          Accounts = "accounts-daemon";
          #Cron = "cronie";
          Beesd = "beesd@root";
          Tailscale = "tailscaled";
        };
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
      users.defaultUserShell = pkgs.zsh;
      #programs.zoxide.enableZshIntegration = true;
      environment.shells = [ pkgs.zsh ];
      environment.pathsToLink = [
        "/share/zsh"
      ];
    })
    (lib.mkIf cfg.docs {
      environment.systemPackages = [
        pkgs.man-pages
        pkgs.man-pages-posix
        pkgs.cheat
        pkgs.cht-sh
        pkgs.navi
        pkgs.nurl
      ];
      documentation.nixos.enable = true;
      documentation.man.enable = true;
      documentation.man.man-db.enable = false;
      documentation.man.mandoc.enable = true;
      documentation.man.generateCaches = true;
    })
    (lib.mkIf cfg.vmtest {
      users.users.nixosvmtest.isSystemUser = true;
      users.users.nixosvmtest.initialPassword = "hellohowareyou?";
      users.groups.nixosvmtest = { };
      users.users.nixosvmtest.group = "nixosvmtest";

      sops.secrets."encryption/stellar" = { };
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

      virtualisation = {
        vmVariantWithDisko = {
          virtualisation.fileSystems."/persist".neededForBoot = lib.mkForce true;
          virtualisation.disko.devices.disk.nvme-crypt.imageSize = "10GB";
          virtualisation.disko.memSize = 2048;
          virtualisation.cores = 3;
          virtualisation.boot.initrd.secrets = lib.mkForce {
            "/etc/secret" = /etc/secret;
          };
          /*
            fileSystems."/persist".neededForBoot = neededForBoot true;
            disko.devices.disk.nvme.content.partitions.luks.content.passwordFile =
            lib.mkForce
              config.sops.secrets."encryption/stellar".path;
          */
          #memorySize = 2048;

          #diskImage = lib.mkOverride 10 null;
        };
      };
    })
    (lib.mkIf cfg.emergency {
      boot.initrd.systemd.emergencyAccess = "$y$j9T$LSLJIAlFbp6k3cetejjE60$vcn.wkp7k/hmYG525hhkID5qCM8DXBQWsoqky.2kQ.4";
      boot.initrd.systemd.initrdBin = [ ];
      systemd.enableEmergencyMode = true; # !!! TODO !!! TO REMOVE !!!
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
          AllowTcpForwarding yes
          X11Forwarding yes
          AllowAgentForwarding yes
          AllowStreamLocalForwarding yes
          AuthenticationMethods publickey
          X11UseLocalhost no
          StreamLocalBindUnlink yes
        '';
      };
    })
    (lib.mkIf cfg.cleanup {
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
    (lib.mkIf cfg.autoupdate {
      system.autoUpgrade = {
        enable = true;
        flake = "git:git.disroot.org/me/my-little-flake";
        flags = [
          "--update-input"
          "nixpkgs"
          "-L"
        ];
        dates = "09:00";
        randomizedDelaySec = "45min";
        persistent = true;
      };
    })
    (lib.mkIf cfg.hardening {
      # boot.kernelPackages = pkgs.linuxPackages_hardened;
      boot.kernelModules = [ "tcp_bbr" ];
      boot.kernel.sysctl = {
        "kernel.sysrq" = 1;
        "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
        "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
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
    (lib.mkIf cfg.av {
      environment.systemPackages = [
        pkgs.clamav
        pkgs.clamtk
      ];
      services.clamav.daemon.enable = true;
      services.clamav.updater.enable = true;
      services.clamav.scanner.enable = true;
      services.clamav.scanner.scanDirectories =
        builtins.catAttrs "dirPath" (config.environment.persistence."/persist".directories)
        ++ [
          "/home"
          "/persist"
        ]; # :-)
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
