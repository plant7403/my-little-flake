# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
/*
  !! THIS IS HOW TO RUN NIXOS ANYWHERE (almost)
  nix run github:nix-community/nixos-anywhere -- --generate-hardware-config nixos-generate-config ./hosts/horizon/hardware-configuration.nix --build-on-remote --copy-host-keys --extra-files /persist/sops-nix/ --flake flake.nix#horizon root@192.168.1.159
  !! THEN BOOT INTO USB AGAIN
  cryptsetup /dev/nvme0n1 name
  mount name name/
  cd name
  btrfs subvolume snapshot -r @ROOT @ROOT-BLANK
  !! TO ADD SOPS KEYS
  edit .sops.yaml
*/
{
  pkgs,
  inputs,
  outputs,
  lib,
  ...
}:
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    ./services
    ./sops.nix
    ./clevis.nix
    #./clevis.nix
    ./../common/users/egor.nix
    ./../common/users/inti.nix
    ./../common/users/root.nix

    ./disk-config.nix
    #./ssh.nix
    #./camera.nix

  ]
  ++ (builtins.attrValues outputs.nixosModules);

  modules.gnome = {
    enable = true;
    autologin = false;
    isSteamDeck = true;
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
    hostname = "horizon";
    impermanence = true;
  };

  modules.system = {
    ssh = true;
    autoupdate = true;
    cleanup = true;
    hardening = true;
    av = true;
    info = {
      hostname = "horizon";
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
  modules.stylix.enable = true;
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
  programs.xwayland.enable = true;

  jovian = {
    steam = {
      enable = true;
      autoStart = true;
      user = "egor";
      desktopSession = "gnome";
      #updater.splash = "jovian";
    };
    decky-loader = {
      enable = false;
      package = pkgs.decky-loader-prerelease;
    };
    devices.steamdeck = {
      enable = true;
      autoUpdate = true;
      enableGyroDsuService = true;
    };
  };

  nixpkgs.config.allowUnfree = true;
  programs = {
    nix-ld.enable = true;
  };
  # boot.kernelParams = [ "clearcpuid=514" ];
  modules.transmission = {
    enable = true;
    sops = true;
    persist = true;
  };

  environment.systemPackages = [
    #pkgs.protonup-qt
    pkgs.lutris
    pkgs.steamdeck-firmware

    pkgs.ryubing
    pkgs.steam-rom-manager

    #pkgs.heroic
    pkgs.protontricks

    /*
      pkgs.maliit-framework
       pkgs.maliit-keyboard
    */
    # support both 32- and 64-bit applications
    pkgs.wineWow64Packages.stable

    # support 32-bit only
    pkgs.wine

    # support 64-bit only
    (pkgs.wine.override { wineBuild = "wine64"; })

    # wine-staging (version with experimental features)
    pkgs.wineWow64Packages.staging

    # winetricks (all versions)
    pkgs.winetricks

    # native wa64yland support (unstable)
    pkgs.wineWow64Packages.waylandFull

    pkgs.lz4

   # pkgs.gtksourceview
    pkgs.fontconfig
  ];

  powerManagement.cpuFreqGovernor = "schedutil";

  programs.nix-ld.libraries = [
    # Add any missing dynamic libraries for unpackaged programs
    pkgs.lz4
    pkgs.stdenv.cc.cc
    pkgs.zlib
    pkgs.fuse3
    pkgs.icu
    pkgs.nss
    pkgs.openssl
    pkgs.curl
    pkgs.expat
    pkgs.lz4
    pkgs.glib # libgobject-2.0.so.0, libglib-2.0.so.0, libgio-2.0.so.0
    pkgs.nss # libnss3.so, libnssutil3.so, libsmime3.so
    pkgs.nspr # libnspr4.so
    pkgs.at-spi2-atk # libatk-1.0.so.0, libatk-bridge-2.0.so.0
    pkgs.cups.lib # libcups.so.2
    pkgs.dbus.lib # libdbus-1.so.3
    pkgs.libdrm # libdrm.so.2
    pkgs.gdk-pixbuf # libgdk_pixbuf-2.0.so.0
    #gtk3 # libgtk-3.so.0
    pkgs.pango # libpango-1.0.so.0
    pkgs.cairo # libcairo.so.2
    pkgs.xorg.libX11 # libX11.so.6
    pkgs.xorg.libXcomposite # libXcomposite.so.1
    pkgs.xorg.libXdamage # libXdamage.so.1
    pkgs.xorg.libXext # libXext.so.6
    pkgs.xorg.libXfixes # libXfixes.so.3
    pkgs.xorg.libXrandr # libXrandr.so.2
    pkgs.mesa # libgbm.so.1
    pkgs.expat # libexpat.so.1
    pkgs.xorg.libxcb # libxcb.so.1
    pkgs.libxkbcommon # libxkbcommon.so.0
    pkgs.alsa-lib # libasound.so.2
    pkgs.at-spi2-atk # libatspi.so.0
    pkgs.libgbm
    # here, NOT in environment.systemPackages
  ];

  services.ollama = {
    package = lib.mkForce pkgs.ollama-rocm;
    environmentVariables = {
      HCC_AMDGPU_TARGET = "gfx1033"; # used to be necessary, but doesn't seem to anymore
    };

    # results in environment variable "HSA_OVERRIDE_GFX_VERSION=10.3.0"
    rocmOverrideGfx = "10.3.0";
  };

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

  #services.pppd.enable = true;
  #security.polkit.enable = true;
  #services.accounts-daemon.enable = true;
  #services.udisks2.enable = true;
  #hardware.usbWwan.enable = true;

  #nixpkgs.config.allowUnfree = true;

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  #services.logrotate.checkConfig = false;

  #programs.yubikey-touch-detector.enable = true;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "24.05"; # Did you read the comment?

  environment.persistence."/persist".directories = [
    "/var/lib/decky-loader"

    #"/home/egor/.local/share/Steam"
    "/home/egor/.steam"
  ];
  nixpkgs.config.permittedInsecurePackages = [
    "libsoup-2.74.3"
  ];
  #fileSystems."/home/egor/.local/share/Steam".neededForBoot = true;
  #fileSystems."/home/egor/.steam".neededForBoot = true;
}
