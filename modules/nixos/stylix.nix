{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.stylix;
in
{
  options.modules.stylix = {
    enable = lib.mkEnableOption "style everything";
  };

  config = lib.mkIf cfg.enable {
    stylix = {
      enable = true;
      autoEnable = true;
      homeManagerIntegration = {
        followSystem = true;
        autoImport = true;
      };

      polarity = "dark";
      targets = {
        gnome.enable = true;
        gtk = {
          enable = true;
        };
        #qt = {
        #  enable = true;
        #  platform = lib.mkForce "qtct";
        #};
      };

      base16Scheme = "${pkgs.base16-schemes}/share/themes/moonlight.yaml";
      #base16Scheme = "${pkgs.base16-schemes}/share/themes/unikitty-dark.yaml";
      # Purpledream
      # Pasque
      # Outrun Dark
      # moonlight
      # Gigavolt
      # eris
      # vice
      # Unikitty Dark
      # base16Scheme = {
      #   slug = "metheme";
      #   scheme = "Theme by me";
      #   author = "me";
      #   base00 = "241b26";
      #   base01 = "2f2a3f";
      #   base02 = "46354a";
      #   base03 = "89787f";
      #   base04 = "ffffff";
      #   base05 = "eed5d9";
      #   base06 = "d9c2c6";
      #   base07 = "e4ccd0";
      #   base08 = "877bb6";
      #   base09 = "de5b44";
      #   base0A = "a84a73";
      #   base0B = "c965bf";
      #   base0C = "9c5fce";
      #   base0D = "6a9eb5";
      #   base0E = "78a38f";
      #   base0F = "9e5769";
      # };
      fonts = {
        sansSerif = {
          package = pkgs.nerd-fonts.monofur;
          name = lib.mkForce "Monofur Nerd Font Mono";
        };
        serif = {
          package = pkgs.nerd-fonts.monofur;
          name = lib.mkForce "Monofur Nerd Font Mono";
        };
        monospace = {
          package = pkgs.nerd-fonts.monofur;
          name = lib.mkForce "Monofur Nerd Font Mono";
        };
        emoji = {
          package = pkgs.noto-fonts-color-emoji;
          name = "Noto Color Emoji";
        };
      };

      icons = {
        enable = true;
        dark = "rose-pine-dawn";
        light = "rose-pine-moon";
        package = pkgs.rose-pine-icon-theme;
      };
      cursor = {
        name = "Posy_Cursor";
        package = pkgs.rose-pine-cursor;
        size = 24;
      };
    };
    console.enable = false;
    services.kmscon = {
      enable = true;
      /*
        fonts = [
          {
            font-name = "CaskaydiaMono Nerd Font Mono";
            package = pkgs.nerd-fonts.caskaydia-mono;
          }
        ];
      */
      config = {
        font-name = "CaskaydiaMono Nerd Font Mono";
      };
      config.hwaccel = true;
      useXkbConfig = true;
    };
  };
}
