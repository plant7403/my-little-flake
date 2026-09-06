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

      # Single source of truth for the color scheme: this base16Scheme is
      # followed by home-manager via followSystem (see home-manager/core/theme.nix,
      # which intentionally defines no scheme of its own). Terminals with
      # hand-managed colors opt out of their stylix target instead of
      # duplicating palette values (alacritty in home-manager/stellar.nix,
      # ghostty in home-manager/desktop/ghostty.nix).
      #base16Scheme = "${pkgs.base16-schemes}/share/themes/moonlight.yaml";
      base16Scheme = "${pkgs.base16-schemes}/share/themes/vice.yaml";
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
          package = pkgs.nerd-fonts.sauce-code-pro;
          name = lib.mkForce "SauceCodePro Nerd Font Mono";
        };
        serif = {
          package = pkgs.nerd-fonts.sauce-code-pro;
          name = lib.mkForce "SauceCodePro Nerd Font Mono";
        };
        monospace = {
          package = pkgs.nerd-fonts.sauce-code-pro;
          name = lib.mkForce "SauceCodePro Nerd Font Mono";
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
      opacity.applications = 0.90;
      opacity.desktop = 0.4;
      opacity.popups = 0.92;
      opacity.terminal = 0.4;
    };
    console.enable = false;
    services.kmscon = {
      enable = true;
      config = {
        font-name = "SauceCodePro Nerd Font Mono";
      };
      config.hwaccel = true;
      useXkbConfig = true;
    };
  };
}
