{ outputs, inputs, ... }:
{
  # This is your home-manager configuration file
  # Use this to configure your home environment (it replaces ~/.config/nixpkgs/home.nix)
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

    ./zed/default.nix

    ./sops.nix

    ./programs.nix
    ./omp-mcp.nix
    ./omp-knowledge.nix
    ./omp-knowledge-refresh.nix
    ./persist.nix

    inputs.direnv-instant.homeModules.direnv-instant
  ]
  ++ (builtins.attrValues outputs.homeManagerModules);

  home = {
    username = "inti";
    homeDirectory = "/home/inti";
  };

  programs.home-manager.enable = true;

  modules.yubikey-unlock = {
    enable = true;
  };

  modules.nvim = {
    enable = true;
  };

  xdg.userDirs.createDirectories = true;
  xdg.userDirs.enable = true;

  nix.gc = {
    automatic = true;
    dates = "16:20";
    persistent = true;
  };
  systemd.user.timers.nix-gc.Timer.RandomizedDelaySec = "30m";
  /*
    xdg.userDirs.extraConfig = {
      LC_ALL = "es_ES.UTF-8";
    };
  */

  #systemd.user.startServices = "sd-switch";
  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  home.stateVersion = "25.11";
}
