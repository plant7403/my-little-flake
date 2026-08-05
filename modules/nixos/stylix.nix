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
    #environment.systemPackages = with pkgs; [
    #  rose-pine-gtk-theme
    #];
    stylix = {
      enable = true;
      autoEnable = true;
      homeManagerIntegration = {
        followSystem = true;
        autoImport = true;
      };

      polarity = "dark";
      targets = {
        # gnome.enable = lib.mkForce false;
        gtk = {
          enable = true;
        };
        qt = {
          enable = true;
          platform = lib.mkForce "qtct";
        };
      };

      #base16Scheme = "${pkgs.base16-schemes}/share/themes/moonlight.yaml";
      base16Scheme = "${pkgs.base16-schemes}/share/themes/tokyo-night-dark.yaml";
      # Purpledream
      # Pasque
      # Outrun Dark
      # moonlight
      # Gigavolt
      # eris
      # vice
      # Unikitty Dark

      fonts = {
        sansSerif = {
          package = pkgs.nerd-fonts.monofur;
          name = lib.mkForce "Monofur Nerd Font Mono Bold";
        };
        serif = {
          package = pkgs.nerd-fonts.monofur;
          name = lib.mkForce "Monofur Nerd Font Mono Bold Italic";
        };
        monospace = {
          package = pkgs.nerd-fonts.monofur;
          name = lib.mkForce "Monofur Nerd Font Mono Regular";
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
        name = "BreezeX-RosePineDawn-Linux";
        package = pkgs.rose-pine-cursor;
        size = 24;
      };
    };
    console.enable = false;
    services.kmscon = {
      enable = true;
      config = {
        font-name = "Monofur Nerd Font Mono Regular";
      };
      config.hwaccel = true;
      useXkbConfig = true;
    };
  };
}
