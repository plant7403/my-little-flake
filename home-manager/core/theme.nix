{
  pkgs,
  lib,
  config,
  ...
}:
# let
#   inputImage = ./wallpaper.jpg;
#   brightness = "0";
#   contrast = "0";
#   fillColor = "black";
# in
{
  #xdg.configFile.".config/gtk-3.0/settings.ini".force = true;
  #xdg.configFile.".config/gtk-4.0/settings.ini".force = true;
  home.pointerCursor.enable = true;

  stylix = {
    #enable = true;
    enableReleaseChecks = true;
    #stylix.image = /run/current-system/sw/share/backgrounds/gnome/vnc-d.png;
    # image = lib.mkForce (
    #   pkgs.runCommand "dimmed-background.png" { } ''
    #     ${lib.getExe' pkgs.imagemagick "convert"} "${inputImage}" -brightness-contrast ${brightness},${contrast} -fill ${fillColor} $out
    #   ''
    # );
    # image = ./wallpaper.jpg;
    targets = {
      # niri.enable = true;
      # gnome.enable = lib.mkForce false;
      # gtk = {
      #   flatpakSupport.enable = true;
      #   extraCss = ''
      #     window {
      #       border-width: 3px;
      #       border-color: #61e2ff;
      #       border-radius: 12px;
      #     }

      #     window.maximized {
      #       border: 3px solid #5dcfef;
      #       border-radius: 12px;
      #     }

      #     window:not(.maximized) {
      #       border: none;
      #     }

      #     window.csd {
      #       margin: 0px;
      #       border-radius: 12px;
      #       border: 3px solid #72d5ec;
      #     }

      #     window.csd.popup,
      #     window.csd.dialog.message {
      #       border-radius: 12px;
      #       border: 4px solid #7be6f4;
      #     }

      #     window.solid-csd {
      #       margin: 0;
      #       padding: 4px;
      #       border-radius: 12px;
      #       border: 4px solid #78d9fc;
      #     }

      #     window.popup,
      #     window.ssd {
      #       border-radius: 12px;
      #       border: 4px solid #77cff8;
      #     }

      #     .titlebutton {
      #     min-height: 20px;
      #     min-width: 20px;
      #       padding: 1px;
      #       margin: 2.5px;
      #     }

      #     button.titlebutton.close {
      #       background-image: -gtk-gradient(radial, center center, 0, center center, 0.4166666667, to(#fc5753), to(transparent));
      #       color: transparent;
      #     }

      #     button.titlebutton.maximize {
      #       background-image: -gtk-gradient(radial, center center, 0, center center, 0.4166666667, to(#fdbc40), to(transparent));
      #       color: transparent;
      #     }

      #     button.titlebutton.minimize {
      #       background-image: -gtk-gradient(radial, center center, 0, center center, 0.4166666667, to(#33c748), to(transparent));
      #       color: transparent;
      #     }
      #   '';
      # };
    };
    # Color scheme is owned by the system stylix module
    # (modules/nixos/stylix.nix, base16Scheme vice.yaml) and followed here via
    # homeManagerIntegration.followSystem = true. Do NOT define base16Scheme
    # here — a second definition would be dead code / a second source of truth.
  };
  # gtk.theme = lib.mkForce {
  #   package = pkgs.adw-gtk3;
  #   name = "adw-gtk3";
  # };
  #gtk.gtk4.theme = config.gtk.theme;
  xdg.userDirs.setSessionVariables = true;
  # dconf.enable = true;
  # dconf.settings = {
  #   "org/gnome/desktop/interface" = {
  #     accent-color = "teal";
  #   };
  #   /*
  #     "org/gnome/desktop/input-sources" = {
  #       xkb-options = [ "ctrl:nocaps" ];
  #     };
  #   */
  # };

  /*
    gtk = {
      gtk3.extraConfig = {
        Settings = ''
          gtk-application-prefer-dark-theme=1
        '';
      };

      gtk4.extraConfig = {
        Settings = ''
          gtk-application-prefer-dark-theme=1
        '';
      };
    };
  */

  #qt.enable = true;
  #qt.platformTheme = lib.mkForce "qtct";
  /*
    qt.style.name = "kvantum";

    home.packages = with pkgs; [

      (catppuccin-kvantum.override {
        accent = "Mauve";
        variant = "Mocha";
      })
    ];

    xdg.configFile."Kvantum/kvantum.kvconfig".source =
      (pkgs.formats.ini { }).generate "kvantum.kvconfig"
        {
          General.Theme = "Catppuccin-Mocha-Mauve";
        };
  */
  /*
    xdg.configFile."Kvantum/kvantum.kvconfig".source =
    (pkgs.formats.ini { }).generate "kvantum.kvconfig"
      {
        General.Theme = "Catppuccin-Mocha-Mauve";
      };
  */

}
