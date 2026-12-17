{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:
with lib;
let
  cfg = config.modules.niri;
  # Local patch overrides the cachix binary; expect a source build on each bump.
  noctalia = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ../../patches/noctalia-fingerprint-thermal-rearm.patch ];
  });
in
{
  options.modules.niri = {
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
    inputs.noctalia-greeter.nixosModules.default
  ];
  config = mkMerge [
    (mkIf cfg.enable {
      # Restored defaults: idle scheduling starved nix-daemon of CPU/IO when
      # the compositor needed bursts; builds were slow and the desktop still stuttered.
      hardware.i2c.enable = true;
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
      services.ollama.enable = lib.mkDefault false;
      services.llama-cpp = {
        enable = lib.mkDefault false;
        settings.port = 8081;
      };
      # services.open-webui.enable = true;
      programs.dconf.enable = true;
      services.displayManager.noctalia-greeter = {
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
        # Host-specific backends (wlr/termfilechooser) live in
        # hosts/stellar/configuration.nix extraPortals.
        extraPortals = [
          # (intentionally empty — see NOTE above)
        ];
        config = {
          common.default = "*";
        };
      };
      # kdeconnect is single-sourced from home-manager
      # (home-manager/stellar.nix services.kdeconnect, which ships the daemon,
      # the user-profile package and the session-bus registration). The NixOS
      # programs.kdeconnect option only adds a second system-profile copy of
      # the same org.kde.kdeconnect service file (-> duplicate-name spam) plus
      # firewall ports that are already opened manually below (1714-1764).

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
        # Patched local build: thermal rearm fix for long lock sessions.
        package = noctalia;
      };

      nix.settings = {
        extra-substituters = [ "https://noctalia.cachix.org" ];
        extra-trusted-public-keys = [
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
        ];
      };

      environment.systemPackages = with pkgs; [
        (python314.withPackages (
          ps: with ps; [
            pip
            ipykernel
          ]
        ))
        libsecret
        gtk4
        ddcutil
        nirius
        wl-clipboard
        wofi-emoji
        pcscliteWithPolkit.out
        glib
        # Same patched derivation as programs.noctalia.package.
        noctalia
        eog

        # NOTE: no xdg-desktop-portal* packages here. They are registered
        # for D-Bus activation via xdg.portal.extraPortals (above + host
        # config); listing them in systemPackages as well exposes the same
        # .service files through system-path a second time (-> dbus
        # duplicate-name spam: Documents/Desktop/PermissionStore/gtk/gnome,
        # plus wlr/termfilechooser impl names).
      ];

      # Home Manager installs KeePassXC into the user profile, which polkitd
      # does not scan for .policy files. Register Quick Unlock system-wide.
      environment.etc."polkit-1/actions/org.keepassxc.KeePassXC.policy".source =
        "${pkgs.keepassxc}/share/polkit-1/actions/org.keepassxc.KeePassXC.policy";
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
        # VLC Chromecast: the TV pulls the stream over HTTP from this host
        # (sout-chromecast-http-port, default 8010). mDNS discovery works
        # without this (avahi opens 5353); playback stalls without it.
        allowedTCPPorts = [ 8010 ];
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
            // klj5: greeter appearance sync must not prompt. Noctalia
            // stages theme files then pkexecs apply-appearance as root;
            // with no working agent in niri sessions the challenge fell
            // back to the helper and died 'Request dismissed'. Scoped to
            // the single action + local active wheel session.
            polkit.addRule(function(action, subject) {
              if (action.id == "org.noctalia.greeter.sync-appearance")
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
        # mDNS for KDE Connect device discovery (icefish/phone-connect,
        # demencia89/androidconnect) — those plugins shell out to
        # `gdbus`/`avahi-browse`, which need a running daemon, not just the
        # avahi package on PATH.
        avahi = {
          enable = true;
          nssmdns4 = true;
          openFirewall = true;
        };
        # NOTE: nothing belongs here — this override is deliberately absent.
        # Only packages NOT auto-registered by their own NixOS modules may be
        # added. dconf (programs.dconf), udisks (services.udisks2) and
        # gnome-keyring (services.gnome.gnome-keyring, which also covers gcr)
        # each add themselves to services.dbus.packages already; listing them
        # again re-registers the identical store path and the broker discards
        # it with duplicate-name spam (dconf x2, udisks x2, gnome-keyring x3
        # incl. its extraPortals copy). gcr_4 sat here despite that note and
        # kept re-registering org.gnome.keyring, org.freedesktop.secrets and
        # org.freedesktop.impl.portal.Secret — 36 error-level entries/day.
        # Same rule as services/systemd.packages for synatudor in
        # hosts/stellar/configuration.nix.
        accounts-daemon.enable = true;
        gnome.gnome-keyring.enable = true;
        graphical-desktop.enable = true;
        udisks2.enable = true;
        udisks2.mountOnMedia = true;
      };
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
