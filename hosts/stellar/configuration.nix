# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  config,
  pkgs,
  nixosModules,
  modules,
  outputs,
  #inputs,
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
    ./../common/users/inti.nix
    ./../common/users/root.nix
    #./../common/desktop/steam.nix
    ./../common/desktop/virtualbox.nix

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
    av = true;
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
    lix = true;
    nh = true;
    ghtoken = true;
    flakeHub = true;
    homeManager = true;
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

  #services.logrotate.checkConfig = false; # TODO check logrotate

  environment.systemPackages = [
    pkgs.xf86_input_wacom
    pkgs.opentabletdriver
    pkgs.pinta
    pkgs.wl-clipboard
    pkgs.gnome.nixos-gsettings-overrides
    pkgs.libnotify
    (pkgs.anki.withAddons [
      (pkgs.ankiAddons.passfail2.withConfig {
        config = {
          again_button_name = "Incorrect";
          good_button_name = "Correct";
        };
      })
    ])
    #easyeffects
    /*
      fprintd-tod
       fprintd
       open-fprintd
       libfprint-tod
       libfprint
       libfprint-2-tod1-goodix-550a
       libfprint-2-tod1-goodix
    */

  ];
  /*
    services.udev.packages = [
      pkgs.android-udev-rules
    ];
  */

  users.users.egor.extraGroups = [
    "podman"
  ];
  users.users.inti.extraGroups = [
    "podman"
  ];

  #systemd.services.nix-daemon.serviceConfig.EnvironmentFile = "/etc/nixos/nix-daemon-environment";

  /*
    # Start the driver at boot
    systemd.services.fprintd = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig.Type = "simple";
    };
  */

  /*
    # Install the driver
    services.fprintd.enable = true;
    # If simply enabling fprintd is not enough, try enabling fprintd.tod...
    services.fprintd.tod.enable = true;
    # ...and use one of the next four drivers
    services.fprintd.tod.driver = pkgs.libfprint-2-tod1-goodix; # Goodix driver module
    #services.fprintd.tod.driver = pkgs.libfprint-2-tod1-elan; # Elan(04f3:0c4b) driver
    #services.fprintd.tod.driver = pkgs.libfprint-2-tod1-vfs0090; # driver for 2016 ThinkPads
    #services.fprintd.tod.driver = pkgs.libfprint-2-tod1-goodix-550a; # Goodix 550a driver (from Lenovo)
    security.pam.services.login.fprintAuth = false;
    security.pam.services.gdm-fingerprint = lib.mkIf (config.services.fprintd.enable) {
      text = ''
        auth       required                    pam_shells.so
        auth       requisite                   pam_nologin.so
        auth       requisite                   pam_faillock.so      preauth
        auth       required                    ${pkgs.fprintd}/lib/security/pam_fprintd.so
        auth       optional                    pam_permit.so
        auth       required                    pam_env.so
        auth       [success=ok default=1]      ${pkgs.gdm}/lib/security/pam_gdm.so
        auth       optional                    ${pkgs.gnome-keyring}/lib/security/pam_gnome_keyring.so

        account    include                     login

        password   required                    pam_deny.so

        session    include                     login
        session    optional                    ${pkgs.gnome-keyring}/lib/security/pam_gnome_keyring.so auto_start
      '';
    };

    nixpkgs.config.allowUnfreePredicate =
      pkg:
      builtins.elem (lib.getName pkg) [
        "libfprint-2-tod1-goodix"
        "libfprint-2-tod1-elan"
        "libfprint-2-tod1-vfs0090"
        "libfprint-2-tod1-goodix-550a"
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
  services.logind.settings.Login.HandleLidSwitch = "poweroff";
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
  services.dashy.virtualHost.domain = "localhost";
  services.dashy.finalDrv = "/var/lib/dashy";

  services.nginx = {
    enable = true;
    virtualHosts."stellar.internal" = {
      #enableACME = true;
      #forceSSL = true;
      root = "/var/www/blog";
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
    defaults.email = "ssl@egor.wtf";
  };

  /*
    environment.systemPackages = with pkgs; [
      (writeShellScriptBin "nixos-rebuild.sh" ''
        // Script without shebang
      '')
    ];
  */

  hardware = {
    graphics.enable = true;
    brillo.enable = true;
  };

  services = {
    gnome.gnome-keyring.enable = true;
    graphical-desktop.enable = true;
    udisks2.enable = true;
  };
  programs.nm-applet.indicator = true;

  services.xserver = {
    #enable = true;
    xkb = {
      layout = "us";
      variant = "";
    };
  };
  services.libinput.enable = true;
  services.tumbler.enable = true;

  services.udev.enable = true;
  #services.envfs.enable = true;
  services.dbus.enable = true;
  services.blueman.enable = true;
  services.gnome.localsearch.enable = true;
  programs.bash.interactiveShellInit = ''
    eval "$(starship init bash)"
  '';
  services.lorri.enable = true;
  programs.mosh.enable = true;

  hardware = {
    #cpu.amd.updateMicrocode = true;
    cpu.intel.updateMicrocode = true;
    enableRedistributableFirmware = true;
  };
  security.auditd.enable = true;
  security.audit = {
    enable = true;
    failureMode = "printk";
    backlogLimit = 65536;
    rateLimit = 0;
    rules = [
      # Monitor execve syscalls for process execution tracking
      "-a exit,always -F arch=b64 -S execve"
      "-a exit,always -F arch=b32 -S execve"

      # Monitor file access on sensitive directories (only existing paths)
      "-w /etc/passwd -p wa -k identity"
      "-w /etc/shadow -p wa -k identity"
      "-w /etc/group -p wa -k identity"
      "-w /etc/sudoers -p wa -k sudo_changes"
      "-w /etc/ssh/sshd_config -p wa -k sshd_config"

      # Monitor secrets (only if directories exist)
      "-w /run/secrets -p rwxa -k sops_secrets"
      "-w /run/secrets.d -p rwxa -k sops_secrets"

      # Monitor network configuration changes
      "-a always,exit -F arch=b64 -S sethostname -S setdomainname -k network"
      "-a always,exit -F arch=b32 -S sethostname -S setdomainname -k network"

      # Monitor time changes
      "-a always,exit -F arch=b64 -S adjtimex -S settimeofday -k time-change"
      "-a always,exit -F arch=b32 -S adjtimex -S settimeofday -S stime -k time-change"
      "-a always,exit -F arch=b64 -S clock_settime -k time-change"
      "-a always,exit -F arch=b32 -S clock_settime -k time-change"

      # Monitor SSH keys
      "-w /root/.ssh -p rwxa -k ssh_keys"
      "-w /home/ghuntley/.ssh -p rwxa -k ssh_keys"

      # Monitor network and DNS configuration
      "-w /etc/hosts -p wa -k network_config"
      "-w /etc/resolv.conf -p wa -k network_config"
      "-w /etc/nsswitch.conf -p wa -k network_config"

      # Monitor certificate and trust stores (existing paths)
      "-w /etc/ssl/certs -p wa -k certificates"

      # Advanced syscall monitoring
      "-a always,exit -F arch=b64 -S ptrace -k injection"
      "-a always,exit -F arch=b32 -S ptrace -k injection"
      "-a always,exit -F arch=b64 -S chmod -S fchmod -S fchmodat -k file_permissions"
      "-a always,exit -F arch=b32 -S chmod -S fchmod -S fchmodat -k file_permissions"
      "-a always,exit -F arch=b64 -S chown -S fchown -S lchown -S fchownat -k file_ownership"
      "-a always,exit -F arch=b32 -S chown -S fchown -S lchown -S fchownat -k file_ownership"

      # Monitor kernel module loading/unloading
      "-a always,exit -F arch=b64 -S init_module -S delete_module -k modules"
      "-a always,exit -F arch=b32 -S init_module -S delete_module -k modules"

      # Monitor mount operations
      "-a always,exit -F arch=b64 -S mount -S umount2 -k mount"
      "-a always,exit -F arch=b32 -S mount -S umount -S umount2 -k mount"
    ];
  };

  programs.regreet.settings.GTK = {
    #cursor_theme_name = cfg.cursorTheme.name;
    #font_name = "${cfg.font.name} ${toString cfg.font.size}";
    #icon_theme_name = cfg.iconTheme.name;
    #theme_name = cfg.theme.name;
  };
  boot = {

    loader.systemd-boot.enable = true;
    loader.systemd-boot.configurationLimit = 16;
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
    kernelParams = [
      "quiet"
      "splash"
      "boot.shell_on_fail"
      "udev.log_priority=3"
      "rd.systemd.show_status=auto"
    ];
    # Hide the OS choice for bootloaders.
    # It's still possible to open the bootloader list by pressing any key
    # It will just not appear on screen unless a key is pressed
    loader.timeout = 0;

    extraModulePackages = [
      config.boot.kernelPackages.v4l2loopback
      config.boot.kernelPackages.rtl88xxau-aircrack
    ];
  };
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

  programs.regreet = {
    enable = true;
    # For this example you'd need to have a version of Adwaita and the font Cantarell installed
    #theme.name = "Adwaita";
    #font = {
    #  name = "Cantarell";
    #  size = 16;
    #};
    #cursorTheme.name = "Adwaita";
  };
}
