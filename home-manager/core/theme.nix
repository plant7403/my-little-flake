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
    #Rosé Pine Moon
    #eris
    #PaperColor Dark
    #Oxocarbon Dark
    #Summerfruit Dark
    #Vice Dark
    #eris
    #
    #
    #
    # base16Scheme = "${pkgs.base16-schemes}/share/themes/vice.yaml";
    #override.base01 = "#252249";

    # base16Scheme = "${pkgs.base16-schemes}/share/themes/moonlight.yaml";

    base16Scheme = {
      slug = "metheme";
      scheme = "Theme by me";
      author = "me";
      base00 = "#27292E";
      base01 = "#32363d";
      base02 = "#4c4f5c";
      base03 = "#685a67";
      base04 = "#656e80";
      base05 = "#9bacce";
      base06 = "#c2cfe9";
      base07 = "#f6f6f9";
      base08 = "#ff29a8";
      base09 = "#85ffe0";
      base0A = "#f0ffaa";
      base0B = "#0badff";
      base0C = "#8265ff";
      base0D = "#00eaff";
      base0E = "#00f6d9";
      base0F = "#ff3d81";
      base10 = "#17191E";
      base11 = "#17191E";
      base12 = "#ff29a8";
      base13 = "#f0ffaa";
      base14 = "#0badff";
      base15 = "#8265ff";
      base16 = "#00eaff";
      base17 = "#00f6d9";
      description = "metheme";
      system = "base16";
      variant = "dark";
    };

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
