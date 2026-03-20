# This is your home-manager configuration file
# Use this to configure your home environment (it replaces ~/.config/nixpkgs/home.nix)
{
  pkgs,
  lib,
  outputs,
  inputs,
  config,
  ...
}:

{
  # You can import other home-manager modules here
  imports = [

    # ./desktop/vscode.nix
    # ./desktop/firefox.nix
    # ./desktop/extensions.nix
    #./desktop/niri.nix
    ./desktop

    # ./core/zsh.nix
    # ./core/gpg.nix
    # ./core/theme.nix
    # ./core/radicle.nix
    ./core

    ./nvim/nvim.nix

    ./sops.nix

    ./programs.nix
    ./persist.nix

    inputs.direnv-instant.homeModules.direnv-instant

  ]
  ++ (builtins.attrValues outputs.homeManagerModules);

  home = {
    username = "egor";
    homeDirectory = "/home/egor";
  };

  programs.home-manager.enable = true;

  /*
    programs.ssh = {
      agentPKCS11Whitelist = "${pkgs.tpm2-pkcs11-esapi}/lib/*";
    };
  */
  programs.gitui.enable = true;

  programs.direnv = {
    #config = "true";
    enable = true;
    enableZshIntegration = true;
    mise.enable = true;
    nix-direnv.enable = true;
    silent = true;
    #stdlib = "true";
  };

  programs.thunderbird = {
    enable = true;
    profiles.default.isDefault = true;
  };

  programs.direnv-instant.enable = true;

  programs.keepassxc = {
    enable = true;
    autostart = true;
    settings = {
      #FdoSecrets.Enabled = true;
      Browser = {
        Enabled = true;
        CustomProxyLocation = null;
        ShowNotification = true;
        UnlockDatabase = true;
        #UpdateBinaryPath = false;
        UseCustomBrowser = true;
        CustomBrowserType = "firefox";
        CustomBrowserLocation = "librewolf";
        AllowLocalhostWithPasskeys = true;
        #CustomExtensionId = "Ds+Kxi99E8PV7sjkisTgnfTkxy8wxQrI3mGLKazeqms=";
      };
      General.ConfigVersion = 2;
      GUI = {
        AdvancedSettings = true;
        ApplicationTheme = "classic";
        CompactMode = false;
        HidePasswords = true;
        ColorPasswords = true;
        ShowTrayIcon = true;
        MinimizeToTray = true;
        MinimizeOnStartup = true;
        MinimizeOnClose = true;
      };
      KeeShare = {

      };
      Security.QuickUnlock = true;
      SSHAgent.Enabled = true;
    };
  };
  programs.rbw = {
    enable = true;
    settings = {
      email = "sensitive_ranging@getgoogleoff.me";
      identity_url = "https://passwords.pak.academy/identity";
      base_url = "https://passwords.pak.academy/";
      ui_url = "https://passwords.pak.academy/";
      notifications_url = "https://passwords.pak.academy/notifications";
      pinentry = pkgs.pinentry-curses;
    };
  };

  programs.distrobox = {
    containers = {
      common-debian = {
        additional_packages = "git";
        entry = true;
        image = "debian:13";
        init_hooks = [
          "ln -sf /usr/bin/distrobox-host-exec /usr/local/bin/podman"
          "ln -sf /usr/bin/distrobox-host-exec /usr/local/bin/pdoman-compose"
        ];
      };
    };
    enableSystemdUnit = true;
    enable = true;
    settings = {
      #container_additional_volumes = "/example:/example1 /example2:/example3:ro";
      container_always_pull = "1";
      container_generate_entry = 0;
      container_image_default = "registry.opensuse.org/opensuse/toolbox:latest";
      container_init_hook = "~/.local/distrobox/a_custom_default_init_hook.sh";
      container_manager = "podman";
      #container_manager_additional_flags = "--env-file /path/to/file --custom-flag";
      #container_name_default = "test-name-1";
      #container_pre_init_hook = "~/a_custom_default_pre_init_hook.sh";
      #container_user_custom_home = "$HOME/.local/share/container-home-test";
      non_interactive = "1";
      skip_workdir = "0";
    };
  };

  programs.freetube.enable = true;
  programs.freetube.settings = {
    allowDashAv1Formats = true;
    checkForUpdates = false;
    defaultQuality = "1080";
    #baseTheme           = "catppuccinMocha";
  };

  programs.ssh.matchBlocks = {
    "*" = {
      forwardAgent = false;
      addKeysToAgent = "no";
      compression = true;
      serverAliveInterval = 0;
      serverAliveCountMax = 3;
      hashKnownHosts = false;
      userKnownHostsFile = "~/.ssh/known_hosts";
      controlMaster = "no";
      controlPath = "~/.ssh/master-%r@%n:%p";
      controlPersist = "no";
      setEnv.TERM = "xterm-256color";
    };
    foo = lib.hm.dag.entryBefore [ "github.com" ] {
      PreferredAuthentications = "publickey";
      IdentitiesOnly = "yes";
      User = "git";
      IdentityFile = "~/.ssh/git";
    };
    bar = lib.hm.dag.entryBefore [ "git.disroot.org" ] {
      PreferredAuthentications = "publickey";
      IdentitiesOnly = "yes";
      User = "git";
      IdentityFile = "~/.ssh/git-disroot";
    };
    pizza = lib.hm.dag.entryBefore [ "git.pak.aacademy" ] {
      PreferredAuthentications = "publickey";
      IdentitiesOnly = "yes";
      User = "git";
      IdentityFile = "~/.ssh/git-disroot";
    };

  };

  programs.element-desktop = {
    enable = true;
    profiles = {
      home = {
        disable_custom_urls = false;
        disable_guests = false;
        disable_login_language_selector = false;
        disable_3pid_login = false;
      };
    };
    settings = ''
      {
        default_server_config = {
          "m.homeserver" = {
              base_url = "https://matrix-client.matrix.org";
              server_name = "matrix.org";
          };
          "m.identity_server" = {
              base_url = "https://vector.im";
          };
        };
        disable_custom_urls = false;
        disable_guests = false;
        disable_login_language_selector = false;
        disable_3pid_login = false;
        force_verification = false;
        brand = "Element";
        integrations_ui_url = "https://scalar.vector.im/";
        integrations_rest_url = "https://scalar.vector.im/api";
      }
    '';
  };

  modules.yubikey-unlock = {
    enable = true;
  };

  modules.syncthing.enable = true;

  home.persistence."/persist" = {
    # blocksort
    directories = [

      ".cache/thumbnails"
      ".config/.mozilla/thunderbird"
      ".config/Element"
      ".config/keepassxc"

      ".config/paperwm"
      ".config/rbw"
      ".config/Signal"

      ".config/VSCodium/User"
      ".DecSync"
      ".gnupg"
      ".librewolf/default"
      ".local/share/direnv"
      ".local/share/keyrings"
      ".local/share/rbw"
      ".local/share/zsh"
      ".local/state/syncthing"
      ".local/share/DBeaverData"

      ".radicle"

      ".Secret"
      ".ssh"
      "42"
      #".steam"

      ".thunderbird"

      "DCIM"
      "Documents"
      "Downloads"
      "Music"
      "my-little-flake"
      "Pak-Unity"
      "Pictures"
      "Campus"

      "Bitwig Studio"
      ".BitwigStudio"
      "Projects"
      "Sync"
      "VirtualBox VMs"

      ".local/share/gnome-shell/extensions/pingbot@gudlenieks.lv"
      ".local/share/Steam"

      ".config/Bitwarden"
      ".config/easyeffects"
      #{
      #  directory = ".local/share/Steam/userdata";

      #}
      # ".cache/nix-index"

      #".config/gsconnect"
      #".config/zsh"

      #".local/state"
      #".steam"

    ];
    # blocksort
    files = [
      ".cache/keepassxc/keepassxc.ini"

      ".config/sops/age/keys.txt"
      ".config/syncthingtray.ini"
      ".screenrc"

      ".z"
      /*
        ".config/distrobox/containers.ini"
        ".config/distrobox/distrobox.conf"
      */

      # ".config/chromium/NativeMessagingHosts"

      # ".mozilla/native-messaging-hosts/org.keepassxc.keepassxc_browser.json"
      #".nix-defexpr/channels_root"

      #".nix-defexpr/channels"
    ];
  };

  xdg.userDirs.createDirectories = true;
  xdg.userDirs.enable = true;

  nix.gc = {
    automatic = true;
    dates = "16:20";
    persistent = true;
  };
  /*
    xdg.userDirs.extraConfig = {
      LC_ALL = "es_ES.UTF-8";
    };
  */

  #systemd.user.startServices = "sd-switch";
  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  home.stateVersion = "24.05";
}
