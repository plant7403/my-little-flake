# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  config,
  pkgs,
  nixosModules,
  modules,
  outputs,
  lib,
  inputs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./services
    ./sops.nix
    ./disk-config.nix
    ./clevis.nix

    ./../common/users/egor.nix
    #./../common/users/inti.nix
    ./../common/users/root.nix
    #./../common/desktop/steam.nix
    ./../common/desktop/virtualbox.nix
    ./../common/optional/forgejo-runner.nix

    inputs.nix-cachyos-kernel.nixosModules
    #./odoo-test.nix # add to specializations or flake/shell
    #nixosModules
  ]
  ++ (builtins.attrValues outputs.nixosModules);

  modules.gnome = {
    enable = true;
    autologin = false;
  };
  modules.ollama = {
    enable = true;
  };
  modules.yggdrasil = {
    enable = false;
    persist = true;
  };

  modules.stylix.enable = true;

  modules.impermanence = {
    enable = true;
    disk = "nvme";
  };

  modules.steam.enable = true;

  modules.xonsh.enable = true;

  modules.sound.enable = true;

  modules.tailscale = {
    enable = true;
    exit = false;
    hostname = "stellar";
    impermanence = true;
  };

  modules.system = {
    ssh = true;
    autoupdate = true;
    cleanup = true;
    hardening = true;
    av = false;
    info = {
      hostname = "stellar";
      user = "egor";
      flakePath = "/home/egor/my-little-flake";
    };
  };
  modules.hardware = {
    tpm = true;
    btrfs = true;
    earlyoom = true;
    printing = false;
    usbguard = {
      enable = false;
      #sops = true;
    };
  };
  modules.frameworks = {
    lix = false;
    nh = true;
    ghtoken = true;
    flakeHub = true;
    homeManager = {
      enable = true;
      variant = "stellar.nix";
    };
    distributed = false;
  };

  modules.yubikey.enable = true;

  networking.firewall = {
    allowedTCPPorts = [
      #11434
      #1080
      33333
      80
      443
    ];
    #allowedUDPPorts = [
    #];
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "24.11";

  services.logrotate.checkConfig = true; # TODO check logrotate

  hardware.opentabletdriver.enable = true;
  hardware.uinput.enable = true;

  environment.systemPackages = [
    pkgs.xf86_input_wacom
    pkgs.opentabletdriver
    pkgs.pinta
    pkgs.wl-clipboard
    pkgs.gnome.nixos-gsettings-overrides
    pkgs.libnotify
    pkgs.gccNGPackages_15.libstdcxx
    pkgs.llvmPackages.libstdcxxClang
    /*
      (pkgs.anki.withAddons [
        (pkgs.ankiAddons.passfail2.withConfig {
          config = {
            again_button_name = "Incorrect";
            good_button_name = "Correct";
          };
        })
      ])
    */
    #easyeffects
    pkgs.wifite2
    pkgs.aircrack-ng
    pkgs.gcc
    pkgs.cmake
    pkgs.clang
    pkgs.llvm
    #pkgs.wireshark
  ];

  users.users.egor.extraGroups = [
    "podman"
  ];
  /*
    users.users.inti.extraGroups = [
      "podman"
    ];
  */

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
  # LAPTOP STUFF - NEW
  services.logind.settings.Login.HandleLidSwitch = "suspend-then-hibernate";
  services.logind.settings.Login.HandleLidSwitchExternalPower = "lock";
  #services.logind.lidSwitchDocked = "ignore";
  # one of "ignore", "poweroff", "reboot", "halt", "kexec", "suspend", "hibernate", "hybrid-sleep", "suspend-then-hibernate", "lock"

  powerManagement.enable = true;
  powerManagement.powertop.enable = true;

  services.thermald.enable = true;

  #services.dashy.virtualHost.enableNginx = true;
  services.dashy.enable = true;
  services.dashy.settings = ''
    {
      appConfig = {
        cssThemes = [
          "example-theme-1"
          "example-theme-2"
        ];
        enableFontAwesome = true;
        fontAwesomeKey = "e9076c7025";
        theme = "thebe";
      };
      pageInfo = {
        description = "My Awesome Dashboard";
        navLinks = [
          {
            path = "/";
            title = "Home";
          }
          {
            path = "https://example.com";
            title = "Example 1";
          }
          {
            path = "https://example.com";
            title = "Example 2";
          }
        ];
        title = "Dashy";
      };
      sections = [
        {
          displayData = {
            collapsed = true;
            cols = 2;
            customStyles = "border: 2px dashed red;";
            itemSize = "large";
          };
          items = [
            {
              backgroundColor = "#0079ff";
              color = "#00ffc9";
              description = "Source code and documentation on GitHub";
              icon = "fab fa-github";
              target = "sametab";
              title = "Source";
              url = "https://github.com/Lissy93/dashy";
            }
            {
              description = "View currently open issues, or raise a new one";
              icon = "fas fa-bug";
              title = "Issues";
              url = "https://github.com/Lissy93/dashy/issues";
            }
            {
              description = "Live Demo #1";
              icon = "fas fa-rocket";
              target = "iframe";
              title = "Demo 1";
              url = "https://dashy-demo-1.as93.net";
            }
            {
              description = "Live Demo #2";
              icon = "favicon";
              target = "newtab";
              title = "Demo 2";
              url = "https://dashy-demo-2.as93.net";
            }
          ];
          name = "Getting Started";
        }
      ];
    }
  '';
  services.dashy.virtualHost.domain = "stellar.internal";
  services.dashy.finalDrv = "/var/lib/dashy";

  services.nginx = {
    enable = true;
    virtualHosts."stellar.internal" = {
      #enableACME = true;
      #forceSSL = true;
      root = "/var/www/dashy";
    };
    virtualHosts."test.stellar.internal" = {
      #enableACME = true;
      #forceSSL = true;
      #root = "/var/www/blog";
      locations."/" = {
        proxyPass = "http://127.0.0.1:9001";
      };
    };
  };

  /*
    networking.firewall.allowedTCPPorts = [
      80
      443
    ];
  */

  security.acme = {
    # Accept the CA’s terms of service. The default provider is Let’s Encrypt, you can find their ToS at https://letsencrypt.org/repository/.
    acceptTerms = true;
    # Optional: You can configure the email address used with Let's Encrypt.
    # This way you get renewal reminders (automated by NixOS) as well as expiration emails.
    defaults.email = "ssl@uwuu.space";
  };

  services.libinput.enable = true;
  services.tumbler.enable = true;

  services.udev.enable = true;
  #services.envfs.enable = true;
  services.dbus.enable = true;
  #services.blueman.enable = true;
  services.gnome.localsearch.enable = true;

  services.lorri.enable = true;
  programs.mosh.enable = true;

  # Configure audit log rotation
  services.logrotate = {
    enable = true;
    settings.audit = {
      files = "/var/log/audit/*.log";
      frequency = "daily";
      rotate = 7;
      compress = true;
      delaycompress = true;
      missingok = true;
      notifempty = true;
      create = "640 root root";
      postrotate = ''
        /bin/kill -HUP `cat /var/run/auditd.pid 2> /dev/null` 2> /dev/null || true
      '';
    };
  };
  /*
    security.auditd = {
      enable = true;
      settings = {
        # local_events = "yes";
        # write_logs = "yes";
        # log_file = /var/log/audit/audit.log;
        #log_group = "root";
        # log_format = "RAW";
        # flush = "INCREMENTAL_ASYNC";
        # freq = 5; # after how many messages to explicitly flush
        # max_log_file = 8; # size in MB per one log file
        # num_logs = 5; # keep n amount of rotated logs
      };
    };
  */
  /*
    security.audit = {
      enable = true;
      failureMode = "printk";
      backlogLimit = 8192;
      rateLimit = 5;
      rules = [
        #"-a exit,always -F arch=b64 -S execve"
        #"-a always,exit -F arch=b64 -S adjtimex -S settimeofday -k time-change"
        "-w /etc/sudoers -p wa -k sudoers_changes"
        "-w /etc/passwd -p wa -k passwd_changes"
        #"-w /etc/group -p wa -k group_changes"
        "-w /etc/shadow -p wa -k shadow_changes"
        "-w /etc/ssh/sshd_config -p wa -k sshd_config_changes"
      ];
    };
  */
  security = {
    sudo = {
      enable = true;
      wheelNeedsPassword = true;
      execWheelOnly = true;
    };
    # apparmor.enable = true;
    # lockKernelModules = true;
  };

  boot = {
    loader.systemd-boot.enable = true;
    loader.systemd-boot.configurationLimit = 10;
    loader.efi.canTouchEfiVariables = true;
    plymouth = {
      enable = true;
      #theme = "rings";
      #themePackages = with pkgs; [
      #  # By default we would install all themes
      #  (adi1090x-plymouth-themes.override {
      #    selected_themes = [ "rings" ];
      #  })
      #];
    };

    # Enable "Silent boot"
    consoleLogLevel = 3;
    initrd.verbose = false;

    # Hide the OS choice for bootloaders.
    # It's still possible to open the bootloader list by pressing any key
    # It will just not appear on screen unless a key is pressed
    #loader.timeout = 0;

    #extraModulePackages = [
    #config.boot.kernelPackages.v4l2loopback
    #config.boot.kernelPackages.rtl88xxau-aircrack
    #];
  };
  #boot.kernelModules = [
  #  "ideapad_laptop"
  #  "uinput"
  #];
  services.irqbalance.enable = lib.mkDefault true;

  #nixpkgs.config.packageOverrides = pkgs: {
  #  intel-vaapi-driver = pkgs.intel-vaapi-driver.override { enableHybridCodec = true; };
  #};

  networking.extraHosts = ''
    127.0.0.2 twitter.com
    127.0.0.2 mobile.twitter.com
    wiki.nixos.org nixos.wiki
    127.0.0.2 picknsave.com
    127.0.0.2 quora.com
  '';

  services.scx = {
    enable = true;
    scheduler = "scx_lavd";
    package = pkgs.scx.rustscheds; # not interested in C scheds
    extraArgs = [ "--autopower" ];
  };
  services.systemd-lock-handler.enable = true; # TODO maybe run some housekeeping tasks
  environment.sessionVariables = {
    XDG_SESSION_TYPE = "wayland"; # absolutly force wayland
    QT_QPA_PLATFORM = "wayland";

    NIXOS_OZONE_WL = 1;

    # desynchronize mouse mouvement from desktop composition
    MUTTER_DEBUG_FORCE_KMS_MODE = "simple";

    # sacrifice a few milliseconds latency in order to gain a smoother frame rate
    CLUTTER_PAINT = "disable-dynamic-max-render-time";

  };
  boot = {
    # Workaround: Out of the box, resuming from hibernation will break sounds.
    #             See https://gitlab.freedesktop.org/pulseaudio/pulseaudio/-/issues/766
    extraModprobeConfig = ''
      options snd-hda-intel model=generic
      options snd-hda-intel snd-intel-dspcfg.dsp_driver=1
      blacklist snd_soc_skl
    '';

    kernelParams = [
      "quiet"
      "splash"
      "boot.shell_on_fail"
      "udev.log_priority=3"
      "rd.systemd.show_status=auto"

      # Workaround: i915 0000:00:02.0: [drm] *ERROR* Atomic update failure on pipe A
      #             See https://www.dedoimedo.com/computers/intel-microcode-atomic-update.html
      "i915.enable_psr=0"

      # Workaround: Seems like guc on VT-d is faulty and may also cause GUC: TLB invalidation response timed out.
      #             It will cause random gpu resets under hw video decoding.
      #             See https://wiki.archlinux.org/title/Dell_XPS_16_(9640)#Random_freezes
      "iommu.strict=1"
      "iommu.passthrough=1"

      # Workaround: i915 0000:00:02.0: [drm] *ERROR* [CRTC:82:pipe A] flip_done timed out
      #             See https://github.com/pop-os/pop/issues/3130
      "i915.dmc_firmware_path=\"\""
    ];
  };

  environment.variables = {
    # Workaround: GPU HANG: ecode 12:1:85dffdfb, in CanvasRenderer [4408]
    #             See https://gitlab.freedesktop.org/mesa/mesa/-/issues/7755
    INTEL_DEBUG = "no32";
  };

  # TPM2 module
  security.tpm2.enable = lib.mkDefault true;
  hardware = {
    brillo.enable = true;

    cpu.intel.updateMicrocode = true;

    rasdaemon.enable = lib.mkDefault true;
    graphics = {
      enable = true;
      extraPackages = with pkgs; [
        # Required for modern Intel GPUs (Xe iGPU and ARC)
        intel-media-driver # VA-API (iHD) userspace
        vpl-gpu-rt # oneVPL (QSV) runtime

        # Optional (compute / tooling):
        intel-compute-runtime-legacy1 # OpenCL (NEO) + Level Zero for Arc/Xe
        # NOTE: 'intel-ocl' also exists as a legacy package; not recommended for Arc/Xe.
        # libvdpau-va-gl       # Only if you must run VDPAU-only apps
      ];
    };
    # May help services that have trouble accessing /dev/dri (e.g., jellyfin/plex):
    # users.users.<service>.extraGroups = [ "video" "render" ];
    firmware = [ pkgs.sof-firmware ];

    enableRedistributableFirmware = lib.mkForce true; # WiFi

    # Workaround: Lenovo wrote bad screen edid firmware that will cause system
    #             not able to use 120Hz screen fresh rate.
    #             Manually patch it with correct value fixes this problem.
    #
    #             TODO: This laptop actually support VRR (Variable refresh rate).
    #                   But I do not have any interests in supporting this.
    #                   PR is welecomed :)
    i2c.enable = lib.mkDefault true; # Touchpad

  };
  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "iHD"; # Prefer the modern iHD backend
    # VDPAU_DRIVER = "va_gl";      # Only if using libvdpau-va-gl
  };

  # May help if FFmpeg/VAAPI/QSV init fails (esp. on Arc with i915):
  #boot.kernelParams = [ "i915.enable_guc=3" ];

  services = {
    fwupd.enable = lib.mkDefault true; # Firmware Upgrades. Partially supported.
    hardware.bolt.enable = lib.mkDefault true; # Thunderbolt
  };
  programs.wireshark.dumpcap.enable = true;
  programs.wireshark.enable = true;
  programs.wireshark.usbmon.enable = true;
  #services.victoriametrics.stateDir
  #services.victoriametrics.retentionPeriod
  ##services.victoriametrics.prometheusConfig
  #services.victoriametrics.package
  #services.victoriametrics.listenAddress
  #services.victoriametrics.extraOptions = [];
  services.victoriametrics.enable = true;
  services.victoriametrics.checkConfig = true;
  services.victoriametrics.basicAuthUsername = "Victoria";
  services.victoriametrics.basicAuthPasswordFile = config.sops.secrets."metrics/victoria".path;
  services.victoriametrics.prometheusConfig = {
    global = {
      #     scrape_intervals = "10s";
    };
    scrape_configs = [
      {
        job_name = "node-exporter";
        # stream_parse = true;
        scrape_interval = "60s";
        static_configs = [
          {
            targets = [ "127.0.0.1:9100" ];
            labels.type = "node";
          }
        ];
      }
      {
        job_name = "victoriametrics";
        # stream_parse = true;
        scrape_interval = "60s";
        static_configs = [ { targets = [ "http://127.0.0.1:8428/metrics" ]; } ];
      }
    ];
  };

  services.prometheus.exporters.node.enable = true;

  # Default port: 9428
  services.victorialogs = {
    enable = true;
    extraOptions = [
      "-retentionPeriod=14d"
    ];
  };

  services.journald.upload = {
    enable = true;
    settings.Upload.URL = "http://localhost:9428/insert/journald";
  };

  /*
    specialisation.NO-DCONF.configuration = {
      home-manager.home.egor.dconf.settings = lib.mkForce { };
    };
  */
  /*
    specialisation.NO-EXTENSIONS.configuration = {
      home-manager.home.egor.dconf.settings = lib.mkForce { };
      home-manager.home.egor.dconf.settings = lib.mkForce { };
    };
  */
  /*
    specialisation.NO-GUI.configuration = {
      #home-manager.home.egor.dconf.settings = lib.mkForce { };
      modules.gnome.enable = lib.mkForce false;
      services.displayManager.enable = lib.mkForce false;
      modules.hardware.btrfs = lib.mkForce false;
      services.locate.enable = lib.mkForce false;
      services.flatpak.enable = lib.mkForce false;
      xdg.portal.enable = lib.mkForce false;

      services.victorialogs.enable = lib.mkForce false;
      modules.frameworks.homeManager.variant = lib.mkForce "home.nix";

      services.xserver.enable = lib.mkForce false;
      programs.xwayland.enable = lib.mkForce false;
      # Enable serial console on ttyS0
      boot.kernelParams = [
        "console=ttyS0,115200"
      ];

      # Disable the upstream getty module's automatic configuration for serial-getty@
      # This prevents conflicts with our custom configuration
      systemd.services."serial-getty@" = {
        enable = false;
      };
      powerManagement.enable = true;
      powerManagement.cpufreq.max = 10000;
      #powerManagement.cpufreq.min = [ ];
      powerManagement.bootCommands = "${pkgs.networkmanager}/bin/nmcli radio wifi off";
      #powerManagement.resumeCommands = "${pkgs.util-linux}/bin/rfkill unblock all";
      powerManagement.scsiLinkPolicy = "min_power";
      powerManagement.cpuFreqGovernor = "powersave";
      #powerManagement.powerUpCommands = "${pkgs.powertop}/bin/powertop --auto-tune";
      #powerManagement.powertop.enable = [ ];
      services.tlp.settings.SATA_LINKPWR_ON_AC = lib.mkForce false;
      services.tlp.settings.SATA_LINKPWR_ON_BAT = lib.mkForce false;
      #powerManagement.powerDownCommands = "${pkgs.hdparm}/sbin/hdparm -B 255 /dev/sda";
      #powerManagement.powertop.preStart = [ ];
      #powerManagement.powertop.postStart = [ ];
      services.logind.settings.Login.HandleLidSwitch = lib.mkForce "poweroff";
      services.logind.settings.Login.HandleLidSwitchExternalPower = lib.mkForce "poweroff";
      services.tlp.enable = lib.mkForce false;
      hardware = {
        brillo.enable = lib.mkForce true;
        cpu.intel.updateMicrocode = lib.mkForce true;
        rasdaemon.enable = lib.mkDefault true;
        graphics.enable = lib.mkForce true;
      };
      # Configure our own serial-getty@ttyS0 service
      systemd.services."serial-getty@ttyS0" = {
        enable = true;
        wantedBy = [ "getty.target" ];
        after = [ "systemd-user-sessions.service" ];
        wants = [ "systemd-user-sessions.service" ];
        serviceConfig = {
          Type = "idle";
          Restart = "always";
          Environment = "TERM=vt220";
          ExecStart = "${pkgs.util-linux}/bin/agetty --login-program ${pkgs.shadow}/bin/login --noclear --keep-baud ttyS0 115200,57600,38400,9600 vt220";
          UtmpIdentifier = "ttyS0";
          StandardInput = "tty";
          StandardOutput = "tty";
          TTYPath = "/dev/ttyS0";
          TTYReset = "yes";
          TTYVHangup = "yes";
          IgnoreSIGPIPE = "no";
          SendSIGHUP = "yes";
        };
      };

      # Enable early console output during boot
      boot.consoleLogLevel = lib.mkForce 7; # Show all kernel messages
      boot.initrd.verbose = true; # Show initrd messages
    };
  */
  services.flatpak.enable = true;
  /*
    systemd.services.flatpak-repo = {
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.flatpak ];
      script = ''
        flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
      '';
    };
  */
  nixpkgs.config.permittedInsecurePackages = [
    "libsoup-2.74.3"
    "electron-39.8.10"
  ];
  xdg.portal.enable = true;
  xdg.portal.config.common.default = "*";

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  # Automatically creates a loader in /lib/* to avoid patching stuff
  # To disable it temporarily use
  # unset NIX_LDS

  programs.nix-ld.dev = {
    enable = true;
    libraries = with pkgs; [
      # List by default
      zlib
      zstd
      stdenv.cc.cc
      curl
      openssl
      attr
      libssh
      bzip2
      libxml2
      acl
      libsodium
      util-linux
      xz
      systemd

      # My own additions
      libxcomposite
      libxtst
      libxrandr
      libxext
      libx11
      libxfixes
      libGL
      libva
      pipewire
      libxcb
      libxdamage
      libxshmfence
      libxxf86vm
      libelf

      # Required
      glib
      gtk2

      # Inspired by steam
      # https://github.com/NixOS/nixpkgs/blob/master/pkgs/by-name/st/steam/package.nix#L36-L85
      networkmanager
      vulkan-loader
      libgbm
      libdrm
      libxcrypt
      coreutils
      pciutils
      zenity
      # glibc_multi.bin # Seems to cause issue in ARM

      # # Without these it silently fails
      libxinerama
      libxcursor
      libxrender
      libxscrnsaver
      libxi
      libSM
      libICE
      gnome2.GConf
      nspr
      nss
      cups
      libcap
      SDL2
      libusb1
      dbus-glib
      ffmpeg
      # Only libraries are needed from those two
      libudev0-shim

      # needed to run unity
      gtk3
      icu
      libnotify
      gsettings-desktop-schemas
      # https://github.com/NixOS/nixpkgs/issues/72282
      # https://github.com/NixOS/nixpkgs/blob/2e87260fafdd3d18aa1719246fd704b35e55b0f2/pkgs/applications/misc/joplin-desktop/default.nix#L16
      # log in /home/leo/.config/unity3d/Editor.log
      # it will segfault when opening files if you don’t do:
      # export XDG_DATA_DIRS=/nix/store/0nfsywbk0qml4faa7sk3sdfmbd85b7ra-gsettings-desktop-schemas-43.0/share/gsettings-schemas/gsettings-desktop-schemas-43.0:/nix/store/rkscn1raa3x850zq7jp9q3j5ghcf6zi2-gtk+3-3.24.35/share/gsettings-schemas/gtk+3-3.24.35/:$XDG_DATA_DIRS
      # other issue: (Unity:377230): GLib-GIO-CRITICAL **: 21:09:04.706: g_dbus_proxy_call_sync_internal: assertion 'G_IS_DBUS_PROXY (proxy)' failed

      # Verified games requirements
      libxt
      libxmu
      libogg
      libvorbis
      SDL
      SDL2_image
      glew110
      libidn
      tbb

      # Other things from runtime
      flac
      freeglut
      libjpeg
      libpng
      libpng12
      libsamplerate
      libmikmod
      libtheora
      libtiff
      pixman
      speex
      SDL_image
      SDL_ttf
      SDL_mixer
      SDL2_ttf
      SDL2_mixer
      libappindicator-gtk2
      libdbusmenu-gtk2
      libindicator-gtk2
      libcaca
      libcanberra
      libgcrypt
      libvpx
      librsvg
      libxft
      libvdpau
      # ...
      # Some more libraries that I needed to run programs
      pango
      cairo
      atk
      gdk-pixbuf
      fontconfig
      freetype
      dbus
      alsa-lib
      expat
      # for blender
      libxkbcommon
      #python315

      libxcrypt-legacy # For natron
      libGLU # For natron

      # Appimages need fuse, e.g. https://musescore.org/fr/download/musescore-x86_64.AppImage
      fuse
      e2fsprogs
    ];
  };

  #NIX_LD = lib.fileContents "${pkgs.stdenv.cc}/nix-support/dynamic-linker";
  users.groups."users-42" = {
    gid = 4225;
    members = [
      "egor"
    ];
  };
  services.locate.enable = true;
  services.locate.output = "/var/cache/locate/db";
  services.locate.extraFlags = [
    "-d"
    "/var/cache/locate/db"
  ];
  #services.locate.interval = 0;
  #services.locate.pruneNames = [ ];
  #services.locate.prunePaths = [ ];

  services.immich = {
    enable = true;
  };

  environment.localBinInPath = true;

  nix.settings.substituters = [
    "https://attic.xuyh0120.win/lantian"
    "https://cache.xinux.uz"
  ];
  nix.settings.trusted-public-keys = [
    "cache.xinux.uz:BXCrtqejFjWzWEB9YuGB7X2MV4ttBur1N8BkwQRdH+0="
    "lantian:EeAUQ+W+6r7EtwnmYjeVwx5kOGEBpjlBfPlzGlTNvHc="
  ];

  users.users.immich = {
    extraGroups = [ "users" ];
  };
  #boot.kernelPatches = [
  #  {
  #    # https://lkml.org/lkml/2023/9/24/381
  #    name = "6M-args.patch";
  #    patch = ./MAX_ARG_STRLEN.patch;
  #  }
  #];

  # let
  #   kernel = pkgs.cachyosKernels.linux-cachyos-latest.override {
  #     # Customize CachyOS settings
  #     cpusched = "bore";
  #     lto = "thin";
  #     processorOpt = "x86_64-v3";
  #     hzTicks = "1000";
  #     bbr3 = true;
  #     hardened = false;
  #   };
  # in
  #{
  # nixpkgs.overlays = [ nix-cachyos-kernel.overlays.pinned ];
  # boot.kernelPackages = (pkgs.linuxKernel.packagesFor kernel).extend (
  # final: prev: {
  # zfs_cachyos = pkgs.cachyosKernels.zfs-cachyos.override {
  # inherit kernel;
  # };
  # }
  # );
  # boot.kernelPackages = pkgs.linuxPackages_cachyos.cachyOverride {
  #   passthru = pkgs.linuxPackages_cachyos.kernel.passthru // {
  #     open = pkgs.linuxPackages_cachyos.kernel.passthru (o: {
  #       makeFlags = (o.makeFlags or [ ]) ++ [
  #         "CC=${pkgs.llvmPackages.clang-unwrapped}/bin/clang"
  #         "KCFLAGS+=-isystem ${pkgs.glibc.dev}/include"
  #         "KCFLAGS+=-Wno-implicit-function-declaration"
  #       ];
  #     });
  #   };
  #   cachyVars = pkgs.linuxPackages_cachyos.kernel.cachyConfig.cachyVars // {
  #     "_processor_opt" = "GENERIC_V3";
  #     "_localmodcfg" = "true";
  #   };
  # };
  nixpkgs.overlays = [ inputs.nix-cachyos-kernel.overlays.pinned ];
  boot.kernelPackages = pkgs.linuxPackages_cachyos-lto;

  environment.persistence."/persist".directories = [
    "/var/cache/locate"
    config.services.immich.mediaLocation
    config.services.postgresql.dataDir
  ];
  sops.secrets."metrics/victoria".neededForUsers = true;
}
