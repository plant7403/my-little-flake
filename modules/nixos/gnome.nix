{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:
with lib;
let
  cfg = config.modules.gnome;
in
{
  options.modules.gnome = {
    enable = mkEnableOption "service";
    autologin = mkOption {
      type = types.bool;
      default = false;
    };
    remote = mkOption {
      type = types.bool;
      default = false;
    };
    isSteamDeck = mkOption {
      type = types.bool;
      default = false;
    };
  };
  imports = [
    # inputs.noctalia.nixosModules.default
    inputs.noctalia-greeter.nixosModules.default
  ];
  config = mkMerge [
    (mkIf cfg.enable {
      # Restored defaults: idle scheduling starved nix-daemon of CPU/IO when
      # GNOME needed bursts; builds were slow and the desktop still stuttered.
      hardware.i2c.enable = true;
      # boot.extraModulePackages = with config.boot.kernelPackages; [ ddcci-driver ];
      boot.kernelModules = [
        "i2c-dev"
        "ddcci-backlight"
      ];
      services.udev.extraRules =
        let
          bash = "${pkgs.bash}/bin/bash";
          ddcciDev = "AUX USBC4/DDI TC4/PHY TC4";
          ddcciNode = "/sys/bus/i2c/devices/i2c-17/new_device";
        in
        ''
          KERNEL=="i2c-[0-9]*", GROUP="i2c", MODE="0660"
          SUBSYSTEM=="i2c", ACTION=="add", ATTR{name}=="${ddcciDev}", RUN+="${bash} -c 'sleep 30; printf ddcci\ 0x37 > ${ddcciNode}'"
        '';
      # services.displayManager.gdm.enable = true;
      # services.desktopManager.gnome.enable = false;
      #services.gnome.sushi.enable = true;

      #  services.gnome.core-apps.enable = false;
      #  services.gnome.core-developer-tools.enable = false;
      #  services.gnome.games.enable = false;
      # services.gnome.localsearch.enable = true;
      # mkDefault: stellar already disables via hosts/stellar/configuration.nix:37
      services.ollama.enable = lib.mkDefault false;
      services.llama-cpp = {
        enable = lib.mkDefault false;
        settings.port = 8081;
      };
      # services.open-webui.enable = true;
      programs.dconf.enable = true;
      programs.noctalia-greeter = {
        enable = true;
        # Optional configuration
        greeter-args = "";
        # Full declarative greeter.toml (overwritten on each activation).
        # See examples/greeter.toml for every key (appearance.palette, output, …).
        settings = {
          cursor = {
            theme = "BreezeX-RosePineDawn-Linux";
            size = 24;
            path = "${pkgs.rose-pine-cursor}/share/icons";
          };
          auth = {
            allow_empty_password = true;
          };
          appearance = {
            hide_logo = true;
          };
          keyboard = {
            layout = "us";
          };
        };
      };
      xdg.mime.enable = true;
      xdg.portal = {
        enable = true;
        xdgOpenUsePortal = true;
        # NOTE: the xdg.portal module always includes base xdg-desktop-portal
        # itself, and programs.niri pulls gnome (screencast) + gtk
        # (via wayland-session) into extraPortals — listing any of them here
        # re-registers the identical store path (-> duplicate-name spam).
        # Host-specific backends (wlr/termfilechooser/kde) live in
        # hosts/stellar/configuration.nix extraPortals.
        extraPortals = [
          # (intentionally empty — see NOTE above)
        ];
        config = {
          common.default = "*";
        };
      };
      # services.gvfs.enable = true;
      # kdeconnect is single-sourced from home-manager
      # (home-manager/stellar.nix services.kdeconnect, which ships the daemon,
      # the user-profile package and the session-bus registration). The NixOS
      # programs.kdeconnect option only adds a second system-profile copy of
      # the same org.kde.kdeconnect service file (-> duplicate-name spam) plus
      # firewall ports that are already opened manually below (1714-1764).
      # programs.kdeconnect.enable = true;
      # services.greetd = {
      #   enable = true;
      #   settings = {
      #     default_session = {
      #       command = "${config.programs.niri.package}/bin/niri-session";
      #       user = "inti";
      #     };
      #   };
      # };

      # NixOS otherwise injects a stripped PATH via Environment= on the niri.service
      # unit which shadows the imported user-manager PATH. Disabling the default
      # lets niri inherit the full PATH set up by niri-session.
      systemd.user.services.niri.enableDefaultPath = false;
      programs.niri.enable = true;
      programs.niri.useNautilus = true;

      programs.noctalia = {
        enable = true;
        systemd.enable = true;
        recommendedServices.enable = true;
        # Flake stable (cachix-cached). Module default is pkgs.noctalia
        # (beta, no binary cache -> 30+ min source rebuild every bump).
        package = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
      };

      # programs.waybar.enable = true; # top bar
      # environment.systemPackages = with pkgs; [
      #   alacritty
      #   fuzzel
      #   swaylock
      #   mako
      #   swayidle
      # ];

      nix.settings = {
        extra-substituters = [ "https://noctalia.cachix.org" ];
        extra-trusted-public-keys = [
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
        ];
      };

      environment.systemPackages = with pkgs; [
        (python314.withPackages (ps: with ps; [ pip ]))
        # gnome-tweaks
        libsecret
        gtk4
        ddcutil
        nirius
        #xorg.xprop
        #gdm-settings
        #snoop
        #ghostty
        #refine
        wl-clipboard
        wofi-emoji
        pcscliteWithPolkit.out
        glib
        # Flake stable (cachix-cached). Do NOT use pkgs.noctalia (beta,
        # no binary cache -> 30+ min source rebuild every bump).
        inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default

        #copyq
        #gpaste

        # gnome-disk-utility
        eog
        #gnome-calculator

        # NOTE: no xdg-desktop-portal* packages here. They are registered
        # for D-Bus activation via xdg.portal.extraPortals (above + host
        # config); listing them in systemPackages as well exposes the same
        # .service files through system-path a second time (-> dbus
        # duplicate-name spam: Documents/Desktop/PermissionStore/gtk/gnome,
        # plus wlr/termfilechooser impl names).
      ];
      #++ builtins.filter lib.attrsets.isDerivation (builtins.attrValues pkgs.nerd-fonts);

      # services.sysprof.enable = true;
      hardware.sensor.iio.enable = true;
      programs.xwayland.enable = true;

      networking.firewall = rec {
        allowedTCPPortRanges = [
          {
            from = 1714;
            to = 1764;
          }
        ];
        allowedUDPPortRanges = allowedTCPPortRanges;
      };

      programs.seahorse.enable = true; # enable the graphical frontend
      system.tools.nixos-rebuild.enableRun0Elevation = true;
      security = {
        rtkit.enable = true;
        polkit = {
          adminIdentities = [
            "unix-user:inti"
            "unix-group:wheel"
          ];
          # services.displayManager.cosmic-greeter.enable = true;
          # environment.cosmic.excludePackage
          # services.displayManager.cosmic-greeter.package
          # services.desktopManager.cosmic.enable = true;
          # services.desktopManager.cosmic.xwayland.enable = true;
          # services.desktopManager.cosmic.showExcludedPkgsWarning =
          #services.gvfs.enable = true;
          /*
            nixpkgs.overlays = [
              (_final: prev: {
                nemo = prev.nemo.overrideAttrs (nprev: {
                  buildInputs =
                    nprev.buildInputs
                    ++ (with pkgs.gst_all_1; [
                      gst-plugins-good
                      gst-plugins-bad
                    ]);
                });
              })
            ];
          */

          enablePkexecWrapper = true;
          enable = true;
          extraConfig = ''
            polkit.addRule(function(action, subject) {
              if ( subject.isInGroup("users") && (
               action.id == "org.freedesktop.login1.reboot" ||
               action.id == "org.freedesktop.login1.reboot-multiple-sessions" ||
               action.id == "org.freedesktop.login1.power-off" ||
               action.id == "org.freedesktop.login1.power-off-multiple-sessions"
              ))
              { return polkit.Result.YES; }
            })
            polkit.addRule(function(action, subject) {
              if (action.id == "org.freedesktop.systemd1.manage-units" &&
                //action.lookup("unit") == "run*")  &&
                subject.isInGroup("wheel"))
                {
                  return polkit.Result.YES;
                }
            })
          '';
        };
      };
      security.pam.services.login.enableGnomeKeyring = true;
      programs.gnome-disks.enable = true;
      services = {
        # xserver.enable = true;
        dbus.enable = true;
        dbus.implementation = "broker";
        # NOTE: only packages NOT auto-registered by their own NixOS modules
        # belong here. dconf (programs.dconf), udisks (services.udisks2) and
        # gnome-keyring (services.gnome.gnome-keyring, which also covers gcr)
        # each add themselves to services.dbus.packages already; listing them
        # again produced identical-store-path duplicate-name spam
        # (dconf x2, udisks x2, gnome-keyring x3 incl. its extraPortals copy).
        dbus.packages = builtins.attrValues {
          inherit (pkgs)
            gcr_4
            ;
        };
        accounts-daemon.enable = true;
        gnome.gnome-keyring.enable = true;
        graphical-desktop.enable = true;
        udisks2.enable = true;
        udisks2.mountOnMedia = true;
      };
      # services.scx-loader.enable = true;
      # programs.nm-applet.indicator = true;
    })
    (mkIf cfg.autologin {
      # Enable automatic login for the user.

      services.displayManager.autoLogin.enable = true;
      services.displayManager.autoLogin.user = "inti";
      # Workaround for GNOME autologin: https://github.com/NixOS/nixpkgs/issues/103746#issuecomment-945091229
      systemd.services."getty@tty1".enable = false;
      systemd.services."autovt@tty1".enable = false;
    })
    (mkIf cfg.remote {
      # minimized for clarity.
      # Some of these might not be needed. After some trial and error
      # I got this working with these configs.
      # I do not have the patience to rn an elimination test.

      # services.gnome.gnome-remote-desktop.enable = true;

      #services.xrdp.enable = true;
      #services.xrdp.defaultWindowManager = "${pkgs.gnome-session}/bin/gnome-session";
      #services.xrdp.openFirewall = true;

      # environment.systemPackages = with pkgs; [
      #   gnome-session
      # ];

      # Open ports in the firewall.
      networking.firewall = {
        enable = true;
        allowedTCPPorts = [ 3389 ];
        allowedUDPPorts = [ 3389 ];
      };
    })

    (mkIf cfg.isSteamDeck {
      services.xserver.displayManager.gdm.enable = mkForce false;
    })
  ];
}
