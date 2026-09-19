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
    ./clevis.nix
    ./nym.nix

    ./../common/users/inti.nix
    ./../common/users/root.nix
    ./../common/virtualization.nix
    ./../common/forgejo-runner.nix
    ./../common/nix_ld.nix
    # ./nrf.nix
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

  modules.steam.enable = true;

  modules.xonsh.enable = true;

  modules.sound.enable = true;

  # Single-location power policy lives in modules/nixos/power.nix (todo 2).
  modules.power.enable = true;

  modules.oplire = {
    enable = true;
    daemon.enable = true;
    daemon.backend = "native";
    # Reverted 2026-09-12: verbose upstream tracing done, back to false.
    daemon.verbose = false;
    # Upstream MUST stay local (never an external website).
    # :3000 is the local opencode serve; its /v1/* chat route question is still open (iqy).
    daemon.upstream = "http://localhost:3000";
    daemon.apiKeyFile = "/run/secrets/oplire-api-key";
    # 90u: ps-clean daemon — key via sops-template EnvironmentFile
    # (OPLIRE_API_KEY env, binary built with api-key-env.patch);
    # LoadCredential from apiKeyFile stays as fallback availability.
    daemon.apiKeyEnvFile = config.sops.templates."oplire-daemon-env".path;
  };

  # Animated wallpaper daemon (niri/Wayland). Package from nixpkgs, no vendoring.
  # See NOTE in modules/nixos/awww.nix: noctalia draws its own wallpaper layer,
  # so drive wallpapers via `awww img` or turn noctalia wallpaper off if they fight.
  # Base is now full-beautiful (video wallpaper available, mpvpaper xor awww);
  # basic-gui spec still forces false.
  modules.awww.enable = true;

  modules.passless = {
    enable = true;
    backend = "tpm";
    tpm.portable = true;
    enableAgent = true;
  };

  services.herdr.enable = true;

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
  modules.adb.enable = true;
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
          "fprintd"
          "u2f"
          "pinpam"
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

  # Second-factor priority: finger > YubiKey-if-inserted > TPM PIN > password.
  # The pinpam master-key decision substack is sorted by parent rule order, so
  # fprintd must lead the parent stack. u2f must be in successRules above,
  # otherwise a YubiKey login short-circuits past the master-key/keyring stages
  # and the Login keyring stays locked. Offsets are relative per pam.nix docs.
  security.pam.services = {
    login.rules.auth.fprintd.order = config.security.pam.services.login.rules.auth.u2f.order - 50;
    sudo.rules.auth.fprintd.order = config.security.pam.services.sudo.rules.auth.u2f.order - 50;
    polkit-1.rules.auth.fprintd.order = config.security.pam.services.polkit-1.rules.auth.u2f.order - 50;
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
  system.stateVersion = "25.11";
  nixpkgs.config.permittedInsecurePackages = [
    "segger-jlink-qt4-952"
  ];
  environment.systemPackages = [
    pkgs.xf86_input_wacom
    pkgs.libnotify
    pkgs.synatudor
    pkgs.nss
    pkgs.tcb
    pkgs.dbus

    # ── T0 prebuilt trio (3bw) ──
    pkgs.skillreaper
    pkgs.showagent
    pkgs.tmuxlet

    # ── T1a fleet (1od) ──
    pkgs.agentty
    pkgs.gridbash
    pkgs.wt
    pkgs.tu
    pkgs.contextzip
    pkgs.schliff
    pkgs.agentdiff

    # ── T2 heavy UX (buj) ──
    pkgs.jcode
    pkgs.codewhale
    pkgs.hax

    # ── herdr + data pkgs (c0p) ──
    pkgs.herdr
    pkgs.pi-mem
    pkgs.pi-reflect

    # ── additional packages ──
    pkgs.agent-manager
    pkgs.dvalincode
    pkgs.hcom
    pkgs.nh-eval-profile
    pkgs.ntm
    pkgs.openharness
    pkgs.zap
    pkgs.sops-mcp
  ];
  #services.homed.enable = true;
  # LAPTOP STUFF - NEW
  # AC never sleeps; battery may sleep (owner 2026-09-19): lid-close on
  # external power or docked only locks the screen, never suspends. On
  # battery (undocked, no external power) lid-close suspends.
  # IdleAction stays ignore: logind idle can't split AC/BAT, and no
  # idle daemon runs under Niri — GNOME idle-suspend is owned by the
  # dconf sleep-inactive-* keys instead.
  services.logind.settings.Login.HandleLidSwitch = "suspend";
  services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";
  services.logind.settings.Login.HandleLidSwitchDocked = "ignore";
  services.logind.settings.Login.IdleAction = "ignore";
  # services.logind.lidSwitchDocked = "ignore";
  # one of "ignore", "poweroff", "reboot", "halt", "kexec", "suspend", "hibernate", "hybrid-sleep", "suspend-then-hibernate", "lock"
  # HandleSuspendKey/HandleHibernateKey intentionally unset: upstream logind
  # defaults (suspend/hibernate) fire on explicit keypress only — manual
  # `systemctl suspend` and the suspend key keep working.

  # Power policy migrated to modules/nixos/power.nix (single location,
  # battery-profiles todo 2): powerManagement.enable, powertop.enable=false
  # (meter only), cpuFreqGovernor powersave base, thermald — all there.

  services.libinput.enable = true;
  services.tumbler.enable = true;

  hardware.uinput.enable = true;

  services.cloudflare-warp.enable = true;

  services.cloudflare-warp.openFirewall = true;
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
  # Deploy the failure-notify script to /etc
  environment.etc."failure-notify.sh" = {
    source = ./failure-notify.sh;
    mode = "0755";
  };

  systemd.services."failure-notification@" = {
    description = "Notify, file beads issue, and optionally autofix a failed systemd unit";
    environment = {
      PATH = lib.mkForce "${lib.makeBinPath (
        with pkgs;
        [
          bash
          coreutils
          gnugrep
          gawk
          jq
          libnotify # notify-send
          systemd # journalctl, systemctl, loginctl
          beads # bd
        ]
      )}";
      DISPLAY = ":0";
      DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/1000/bus";
      XDG_RUNTIME_DIR = "/run/user/1000";
      SYSTEM_USER = "inti";
    };

    serviceConfig = {
      Type = "oneshot";
      User = "inti";
      ExecStart = "/etc/failure-notify.sh %i";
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
    checkConfig = true; # TODO(iqy): confirm checkConfig validates audit logrotate settings on rebuild
    extraArgs = [ "--state=/persist/var/lib/logrotate.status" ];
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
  # NOTE (my-little-flake-8wsp, 2026-09-16): host is Lenovo IdeaPad Flex 5
  # 14IIL05 (DMI product_name 81X1), NOT a ThinkPad. thinkpad_acpi does not
  # load (lsmod empty), /proc/acpi/ibm/fan absent, no hwmon fan*_input/pwm*
  # nodes, `tlp-stat -t` reports "Fan speed = (not available)". Fans are EC
  # auto-controlled; platform_profile + thermald (adaptive) are the only
  # cooling levers. The old `options thinkpad_acpi fan_control=1` +
  # /proc/acpi/ibm/fan udev rule + fan_ctl group were dead config — removed.
  # Do NOT re-add thinkfan/fancontrol (ThinkPad-only / no pwm nodes exist).
  users.users.inti.extraGroups = [
    "video"
    "render"
    "systemd-journal" # failure-notify.sh reads user journal
  ];
  # Workaround: Out of the box, resuming from hibernation will break sounds.
  #             See https://gitlab.freedesktop.org/pulseaudio/pulseaudio/-/issues/766

  boot.extraModprobeConfig = ''
    options snd-hda-intel model=generic
    options snd-hda-intel snd-intel-dspcfg.dsp_driver=1
    blacklist snd_soc_skl
  '';

  # Dead thinkpad_acpi fan udev rule removed (8wsp): no /proc/acpi/ibm/fan
  # on IdeaPad 81X1, so the chgrp/chmod RUN lines never fired.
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

    # Realtek RTL8812AU USB wifi (0bda:8812) uses the in-kernel rtw88_8812au
    # driver (CONFIG_RTW88_8812AU=m in linuxPackages_cachyos-lto). The old
    # out-of-tree rtl8812au package is broken on kernel >= 6.15 and cannot
    # build against the clang-built cachyos kernel (no gcc in the module
    # build env), so it must stay out of extraModulePackages.
    kernelModules = [
      "ideapad_laptop"
      "uinput"
      "rtw88_8812au"
    ];

    kernelParams = [
      "quiet"
      "splash"
      "plymouth.use-simpledrm"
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

    kernel.sysctl."vm.swappiness" = 20;
  };
  services.irqbalance.enable = true;

  #nixpkgs.config.packageOverrides = pkgs: {
  #  intel-vaapi-driver = pkgs.intel-vaapi-driver.override { enableHybridCodec = true; };
  #};
  # TODO(iqy): re-evaluate intel-vaapi-driver enableHybridCodec override if video accel regresses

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
    extraArgs = [ "--autopower" ];
  };
  # services.systemd-lock-handler.enable = true; # TODO(iqy): evaluate for suspend/resume housekeeping tasks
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
        libvdpau-va-gl # Only if you must run VDPAU-only apps
      ];
    };
    # hardware.graphics.extraPackages32 = with pkgs.pkgsi686Linux; [ intel-vaapi-driver ];
    firmware = [ pkgs.sof-firmware ];
    # environment.systemPackages = [];
    i2c.enable = lib.mkDefault true; # Touchpad
  };
  # May help services that have trouble accessing /dev/dri (e.g., jellyfin/plex):
  # environment.systemPackages = [  ];
  # NOTE: synatudor is already in environment.systemPackages (above) and
  # systemd.packages (below); the system broker scans system-path, so a
  # separate services.dbus.packages entry only re-registers the identical
  # net.reactivated.TudorHostLauncher service file (-> duplicate-name spam).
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
  # NOTE: post-resume.target does not exist on this system (verified live),
  # so the resume restart goes through the resume hook instead.
  # Tudor teardown wedge (evidence .omo/evidence/10h-run/tudor-diagnosis-2026-09-15.md):
  # two same-second proofs show sleep entry drives fprintd/tudor_host into the
  # close->lock->ABRT path. Restart the stack on resume; harmless when idle
  # (D-Bus activation idles them again). Lockscreen fingerprint stays enabled.
  powerManagement.resumeCommands = ''
    ${pkgs.systemd}/bin/systemctl restart fprintd.service tudor-host-launcher.service
  '';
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
    VDPAU_DRIVER = "va_gl"; # Only if using libvdpau-va-gl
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

    # NOTE: gnome + gtk backends are already pulled into extraPortals by
    # programs.niri (gnome: screencast support; gtk: via wayland-session) —
    # re-listing them here re-registers the identical store path
    # (-> dbus duplicate-name spam). Only backends with no other provider
    # belong here.
    extraPortals = [
      pkgs.xdg-desktop-portal-wlr
      pkgs.xdg-desktop-portal-termfilechooser
      pkgs.kdePackages.xdg-desktop-portal-kde
      # pkgs.hyprlandPackages.xdg-desktop-portal-hyprland
    ];
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  services.locate = {
    enable = true;
    interval = "weekly";
    prunePaths = [
      "/nix/store"
      "/var/cache"
    ];
  };
  services.locate.output = "/var/cache/locatedb";

  environment.localBinInPath = true;

  nixpkgs.config.segger-jlink.acceptLicense = true;

  services.xserver.wacom.enable = true;
  services.iptsd.enable = true;
  programs.xwayland.enable = true;

  programs.localsend.enable = true;
  programs.localsend.openFirewall = true;

  # nixpkgs.overlays = [ inputs.nix-cachyos-kernel.overlays.pinned ];
  boot.kernelPackages = pkgs.linuxPackages_cachyos-lto;

  environment.persistence."/persist" = {
    directories = [
      config.services.immich.mediaLocation
      # config.services.postgresql.dataDir
    ];
    files = [ "/var/cache/locatedb" ];
  };
  sops.secrets."metrics/victoria".neededForUsers = true;
}
