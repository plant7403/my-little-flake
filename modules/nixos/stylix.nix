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

      # Single source of truth for the color scheme: this metheme is
      # followed by home-manager via followSystem (see home-manager/core/theme.nix,
      # which intentionally defines no scheme of its own). Terminals keep
      # manual transparency overrides on top of the stylix palette instead of
      # disabling their stylix target (alacritty in home-manager/stellar.nix,
      # ghostty in home-manager/desktop/ghostty.nix, zed in
      # home-manager/zed/default.nix).
      base16Scheme = {
        slug = "metheme";
        scheme = "Theme by me";
        author = "me";
        base00 = "27292E";
        base01 = "32363d";
        base02 = "4c4f5c";
        base03 = "A89DB8";
        base04 = "B0BCCC";
        base05 = "EAF2FF";
        base06 = "F2F7FF";
        base07 = "ffffff";
        base08 = "ff29a8";
        base09 = "85ffe0";
        base0A = "f0ffaa";
        base0B = "0badff";
        base0C = "8265ff";
        base0D = "00eaff";
        base0E = "00f6d9";
        base0F = "ff3d81";
        base10 = "17191E";
        base11 = "17191E";
        base12 = "ff29a8";
        base13 = "f0ffaa";
        base14 = "0badff";
        base15 = "8265ff";
        base16 = "00eaff";
        base17 = "00f6d9";
        description = "metheme";
        system = "base16";
        variant = "dark";
      };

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
      # gw5+10: everything ~10% darker (was 0.40 unified) — terminals
      # (alacritty/ghostty via targets), apps, desktop, popups.
      opacity.applications = 0.50;
      opacity.desktop = 0.50;
      opacity.popups = 0.50;
      opacity.terminal = 0.50;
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
