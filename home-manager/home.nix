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

  modules.yubikey-unlock = {
    enable = true;
  };

  modules.syncthing.enable = true;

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
