# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  pkgs,
  outputs,
  lib,
  config,
  inputs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./services
    ./sops.nix
    ./disk-config.nix
    # ./clevis.nix

    ./../common/users/inti.nix
    ./../common/users/root.nix
    ./../common/virtualization.nix
    ./../common/forgejo-runner.nix
    ./../common/nix_ld.nix
    inputs.pinpam.nixosModules.default
    # inputs.nix-cachyos-kernel.overlays.pinned

  ]
  ++ (builtins.attrValues outputs.nixosModules);

  modules.gnome = {
    enable = true;
    autologin = false;
  };
  modules.ollama = {
    enable = false;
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

  # modules.steam.enable = false;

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
    info = {
      hostname = "stellar";
      user = "inti";
      flakePath = "/home/inti/my-little-flake";
    };
  };
  modules.hardware = {
    tpm = true;
    btrfs = true;
    earlyoom = true;
    printing = false;
    usbguard = {
      enable = true;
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
  # Pinpam-specific configurations can go here
  security.pinpam = {
    auth = {
      enable = true;
      services = [
        "sudo"
        "login"
        "polkit"
      ];
    };
    masterKey = {
      enable = true;
      services.login = {
        enable = true;
        # Auth methods whose success should route into the master-key stage.
        # Each is copied into the decision substack as `sufficient` and disabled
        # in the parent stack. List exactly the methods you use; add network /
        # identity methods (e.g. "systemd_home", "ldap", "sss") here too.
        successRules = [
          "pinpam"
          "fprintd"
          "unix"
        ];
        # Keyring rules moved to run after master-key so they capture the
        # stamped token. Defaults to the common keyring/secret modules.
        postAuthRules = [
          "kwallet"
          "gnome_keyring"
          "gnupg"
        ];
      };
    };
  };

  networking.firewall = {
    allowedTCPPorts = [
      #11434
      #1080
      # 33333
      6150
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
  system.stateVersion = "26.11";
  nixpkgs.config.permittedInsecurePackages = [
                 "segger-jlink-qt4-952"
              ];
  environment.systemPackages = [
    pkgs.xf86_input_wacom
    # pkgs.gnome.nixos-gsettings-overrides
    pkgs.ffmpegthumbnailer
    pkgs.ffmpeg-headless
    pkgs.libnotify
    pkgs.nrfutil
    pkgs.nrf5-sdk
    pkgs.sirikali
    # pkgs.encfs # :CCC
    pkgs.nrfconnect
    pkgs.nrf-command-line-tools
    pkgs.nrfconnect-bluetooth-low-energy
    pkgs.nrf-udev
    # pkgs.gccNGPackages_15.libstdcxx
    # pkgs.llvmPackages.libstdcxxClang
    pkgs.gcc
    pkgs.cmake
    pkgs.clang
    pkgs.llvm

    pkgs.wifite2
    pkgs.aircrack-ng
    pkgs.wireshark
    pkgs.synatudor
    # pkgs.libfprint-2-tod1-synatudor
    pkgs.nss
    pkgs.tcb
    pkgs.dbus

  ];
  #services.homed.enable = true;
  # LAPTOP STUFF - NEW
  services.logind.settings.Login.HandleLidSwitch = "ignore";
  services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";
  # services.logind.lidSwitchDocked = "ignore";
  # one of "ignore", "poweroff", "reboot", "halt", "kexec", "suspend", "hibernate", "hybrid-sleep", "suspend-then-hibernate", "lock"

  # powerManagement.enable = true;
  # powerManagement.powertop.enable = true;

  services.thermald.enable = true;

  services.libinput.enable = true;
  services.tumbler.enable = true;

  hardware.uinput.enable = true;

  services.udev.enable = true;
  # services.udev.extraRules = ''
  #   ACTION=="add", SUBSYSTEM=="pci", DRIVER=="pcieport", ATTR{power/wakeup}="disabled"
  #   ACTION=="add", SUBSYSTEM=="usb", DRIVERS=="usb", ATTRS{idVendor}=="06cb", ATTRS{idProduct}=="00be", ATTR{power/persist}="1", RUN="/usr/bin/chmod 444 %S%p/../power/persist"
  # '';
  # systemd.services.shutdownSopsGpg = {
  #   path = [ pkgs.gnupg ];
  #   script = ''
  #     gpgconf --homedir /var/lib/sops --kill gpg-agent
  #   '';
  #   wantedBy = [ "multi-user.target" ];
  # };
  # services.udev.extraRules = ''
  # ACTION=="add", SUBSYSTEM=="usb", DRIVERS=="usb", ATTRS{idVendor}=="06cb", ATTRS{idProduct}=="00be", ATTR{power/persist}="1", RUN="/usr/bin/chmod 444 %S%p/../power/persist"
  # '';
  # udevadm
  systemd.services."failure-notification@" = {
    description = "Send a notification about a failed systemd unit";
    # runs as a temporary user/group and enables several other security precautions
    environment = {
      PATH = lib.mkForce "${lib.makeBinPath (
        with pkgs;
        [
          bash
          dbus
          libnotify # notify-send
        ]
      )}";
      DISPLAY = ":0";
      # Update 1000 to your actual user ID (run: id -u)
      DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/1000/bus";
    };

    serviceConfig = {
      Type = "oneshot";
      # DynamicUser = true;
      User = "inti";
      ExecStart = "${pkgs.libnotify}/bin/notify-send %i";
    };
  };

  # systemd.settings.Manager = ''
  #
  # '';
  #services.envfs.enable = true;
  services.dbus.enable = true;

  #services.blueman.enable = true;

  #services.lorri.enable = true;
  programs.mosh.enable = true;

  # Configure audit log rotation
  services.logrotate = {
    enable = true;
    checkConfig = true; # TODO check logrotate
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
  users.groups.fan_ctl = { };
  users.users.inti.extraGroups = [ "fan_ctl"     "video"
  "render"];
  # Workaround: Out of the box, resuming from hibernation will break sounds.
  #             See https://gitlab.freedesktop.org/pulseaudio/pulseaudio/-/issues/766

  boot.extraModprobeConfig = ''
    options thinkpad_acpi fan_control=1
    options snd-hda-intel model=generic
    options snd-hda-intel snd-intel-dspcfg.dsp_driver=1
    blacklist snd_soc_skl
  '';

  services.udev.extraRules = ''
    ACTION=="add|bind", SUBSYSTEM=="platform", DRIVER=="thinkpad_acpi", RUN+="${pkgs.coreutils}/bin/chgrp fan_ctl /proc/acpi/ibm/fan", RUN+="${pkgs.coreutils}/bin/chmod 0664 /proc/acpi/ibm/fan"
  '';
  security = {
    sudo = {
      enable = true;
      wheelNeedsPassword = true;
      execWheelOnly = true;
    };
    #apparmor.enable = true;
    #lockKernelModules = true;
  };

  boot = {
    loader.systemd-boot.enable = true;
    loader.systemd-boot.configurationLimit = 8;
    loader.efi.canTouchEfiVariables = true;
    plymouth.enable = true;
    # Enable "Silent boot"
    consoleLogLevel = 3;
    initrd.verbose = true;

    # Hide the OS choice for bootloaders.
    # It's still possible to open the bootloader list by pressing any key
    # It will just not appear on screen unless a key is pressed
    # loader.timeout = 0;

    #extraModulePackages = [
    #config.boot.kernelPackages.v4l2loopback
    #config.boot.kernelPackages.rtl88xxau-aircrack
    #];
  };
  boot.kernelModules = [
    "ideapad_laptop"
    "uinput"
  ];
  # services.irqbalance.enable = lib.mkDefault true;

  #nixpkgs.config.packageOverrides = pkgs: {
  #  intel-vaapi-driver = pkgs.intel-vaapi-driver.override { enableHybridCodec = true; };
  #};
  # TODO

  networking.extraHosts = ''
    127.0.0.2 twitter.com
    127.0.0.2 mobile.twitter.com
    wiki.nixos.org nixos.wiki
    127.0.0.2 picknsave.com
    127.0.0.2 quora.com
  '';

  services.scx = {
    enable = true;
    # scheduler = "scx_lavd";
    # package = pkgs.scx.rustscheds; # not interested in C scheds
    # extraArgs = [ "--autopower" ];
  };
  # services.systemd-lock-handler.enable = true; # TODO maybe run some housekeeping tasks
  environment.sessionVariables = {
    XDG_SESSION_TYPE = "wayland"; # absolutly force wayland
    QT_QPA_PLATFORM = "wayland";
    NIXOS_OZONE_WL = 1;
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    # desynchronize mouse mouvement from desktop composition
    MUTTER_DEBUG_FORCE_KMS_MODE = "simple";
    # sacrifice a few milliseconds latency in order to gain a smoother frame rate
    CLUTTER_PAINT = "disable-dynamic-max-render-time";
  };
  boot = {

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
      "i915.enable_guc=3"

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
    # brillo.enable = true;
    cpu.intel.updateMicrocode = true;
    # rasdaemon.enable = lib.mkDefault true;
    graphics = {
      enable = true;
      extraPackages = with pkgs; [
        # Required for modern Intel GPUs (Xe iGPU and ARC)
        intel-media-driver # VA-API (iHD) userspace
        vpl-gpu-rt # oneVPL (QSV) runtime

        # Optional (compute / tooling):
        intel-compute-runtime-legacy1 # OpenCL (NEO) + Level Zero for Arc/Xe
        # NOTE: 'intel-ocl' also exists as a legacy package; not recommended for Arc/Xe.
        libvdpau-va-gl       # Only if you must run VDPAU-only apps
      ];
    };
    # hardware.graphics.extraPackages32 = with pkgs.pkgsi686Linux; [ intel-vaapi-driver ];
    firmware = [ pkgs.sof-firmware ];
    # environment.systemPackages = [];
    enableRedistributableFirmware = lib.mkForce true; # WiFi
    i2c.enable = lib.mkDefault true; # Touchpad
  };
  # May help services that have trouble accessing /dev/dri (e.g., jellyfin/plex):
  # environment.systemPackages = [  ];
  services.dbus.packages = [ pkgs.synatudor ];
  systemd.packages = [
    pkgs.synatudor
    (pkgs.runCommand "toplevel-overrides.conf"
      {
        preferLocalBuild = true;
        allowSubstitutes = false;
      }
      ''
        mkdir -p $out/etc/systemd/system/service.d/
        echo "[Unit]" > $out/etc/systemd/system/service.d/toplevel-overrides.conf
        echo "OnFailure=failure-notification@%n.service" >> $out/etc/systemd/system/service.d/toplevel-overrides.conf
      ''
    )
  ];

  # By default fprintd is activated on the first use.
  # But libfprint-2-tod1-synatudor takes a long time to startup which causes big delays on first authentication attempt.
  # Startup fprintd on boot instead.
  systemd.units."fprintd.service" = {
    wantedBy = [
      "multi-user.target"
    ];
  };
  # systemd.targets."post-resume.target" = {
  #   wants = [ "fprintd.service" ];
  # };
  # security.pam.services.login.fprintAuth = true;
  # security.pam.services.noctalia-greeter = lib.mkIf (config.services.fprintd.enable) {
  #   text = ''
  #     auth       sufficient                  ${pkgs.fprintd}/lib/security/pam_fprintd.so max_tries=5 timeout=10
  #     auth       sufficient                  ${pkgs.pinpam}/lib/security/pam_
  #     auth       required                    pam_shells.so
  #     auth       requisite                   pam_nologin.so
  #     auth       requisite                   pam_faillock.so      preauth
  #     auth       optional                    pam_permit.so
  #     auth       required                    pam_env.so
  #     # auth       [success=ok default=1]      ${pkgs.noctalia-greeter}/lib/security/pam_gdm.so
  #     auth       optional                    ${pkgs.gnome-keyring}/lib/security/pam_gnome_keyring.so

  #     account    include                     login

  #     password   required                    pam_deny.so

  #     session    include                     login
  #     session    optional                    ${pkgs.gnome-keyring}/lib/security/pam_gnome_keyring.so auto_start
  #   '';
  # };
  services.fprintd = {
    enable = true;
    tod.enable = true;
    tod.driver = pkgs.synatudor;
  };
  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "iHD"; # Prefer the modern iHD backend
    VDPAU_DRIVER = "va_gl";      # Only if using libvdpau-va-gl
  };

  services = {
    fwupd.enable = lib.mkDefault true; # Firmware Upgrades. Partially supported.
    hardware.bolt.enable = lib.mkDefault true; # Thunderbolt
  };
  programs.wireshark.dumpcap.enable = true;
  programs.wireshark.enable = true;
  programs.wireshark.usbmon.enable = true;

  xdg.portal = {
    enable = true;
    config = {
      kde.default = [
        "kde"
        "gtk"
        "gnome"
        "wrl"
      ];
      kde."org.freedesktop.portal.FileChooser" = [ "kde" ];

      hyprland.default = [
        "hyprland"
        "gtk"
        "termfilechooser"
      ];
      hyprland."org.freedesktop.portal.FileChooser" = [ "termfilechooser" ];
    };

    extraPortals = [
      pkgs.xdg-desktop-portal-wlr
      pkgs.xdg-desktop-portal-gtk
      pkgs.xdg-desktop-portal-gnome
      pkgs.xdg-desktop-portal-termfilechooser
      pkgs.kdePackages.xdg-desktop-portal-kde
      # pkgs.hyprlandPackages.xdg-desktop-portal-hyprland
    ];
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  # Automatically creates a loader in /lib/* to avoid patching stuff
  # To disable it temporarily use
  # unset NIX_LDS

  #NIX_LD = lib.fileContents "${pkgs.stdenv.cc}/nix-support/dynamic-linker";

  services.locate.enable = true;
  services.locate.output = "/var/cache/locatedb";

  #services.locate.interval = 0;
  #services.locate.pruneNames = [ ];
  #services.locate.prunePaths = [ ];

  # services.immich = {
  #   enable = true;
  # };

  /*
    systemd.services.immich-server = {
      enable = true;
      unitConfig.Requires = [
        "run-media-inti-External.mount"
        "postgresql.target"
      ];
      serviceConfig = {
        Restart = lib.mkForce "no";
      };
    };
  */
  # systemd.mounts = [
  #   {
  #     name = "run-media-inti-External.mount";
  #     onSuccess = "immich-server.service";
  #     where = "/run/media/inti/External/";
  #   }
  # ];
  environment.localBinInPath = true;

  # nix.settings.substituters = [
  #   "https://attic.xuyh0120.win/lantian"
  #   "https://cache.xinux.uz"
  # ];

  # nix.settings.trusted-public-keys = [
  #   "cache.xinux.uz:BXCrtqejFjWzWEB9YuGB7X2MV4ttBur1N8BkwQRdH+0="
  #   "lantian:EeAUQ+W+6r7EtwnmYjeVwx5kOGEBpjlBfPlzGlTNvHc="
  # ];

  #users.users.immich = {
  #  extraGroups = [ "users" ];
  #};

  nixpkgs.config.segger-jlink.acceptLicense = true;

  services.xserver.wacom.enable = true;
  services.iptsd.enable = true;
  programs.xwayland.enable = true;

  programs.localsend.enable = true;
  programs.localsend.openFirewall = true;

  networking.wireless.enable = lib.mkForce true;
  # networking.wireless.networks = {
  #   Eventos = {
  #     # SSID with no spaces or special characters
  #     psk = "42Madrid"; # (password will be written to /nix/store!)
  #   };

  #   echelon = {
  #     # safe version of the above: read PSK from the
  #     pskRaw = "ext:psk_echelon"; # variable psk_echelon, defined in secretsFile,
  #   }; # this won't leak into /nix/store

  #   "echelon's AP" = {
  #     # SSID with spaces and/or special characters
  #     psk = "ijklmnop"; # (password will be written to /nix/store!)
  #   };

  #   "free.wifi" = { }; # Public wireless network
  # };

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
  # nixpkgs.overlays = [ inputs.nix-cachyos-kernel.overlays.pinned ];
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
  # nixpkgs.overlays = [ inputs.nix-cachyos-kernel.overlays.pinned ];
  # boot.kernelPackages = pkgs.linuxPackages_cachyos-lto;

  environment.persistence."/persist" = {
    directories = [
      config.services.immich.mediaLocation
      # config.services.postgresql.dataDir
    ];
    files = [ "/var/cache/locatedb" ];
  };
  sops.secrets."metrics/victoria".neededForUsers = true;
}
