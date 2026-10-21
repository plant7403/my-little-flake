# This is your home-manager configuration file
# Use this to configure your home environment (it replaces ~/.config/nixpkgs/home.nix)
{
  outputs,
  inputs,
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

    ./zed/default.nix

    ./sops.nix

    ./programs.nix
    ./music-beets.nix
    ./pi.nix
    ./omp.nix
    # omp auth-broker + auth-gateway: one Claude subscription shared by
    # every agent on this host (Claude Code, opencode, omp). The broker is
    # the sole writer of the OAuth refresh token; the gateway fronts it.
    ./omp-auth-gateway.nix
    ./hermes.nix
    # omp-first cutover 2026-10-11: every agent skill deploy moved here,
    # targeting ~/.agents/skills which omp scans natively (replaces the
    # ~/.config/opencode/skills customDirectories bridge).
    ./skills.nix
    ./opencode.nix
    ./opencode-orphans.nix
    ./opencode-agentic.nix
    ./agent-manager.nix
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
  /*
    xdg.userDirs.extraConfig = {
      LC_ALL = "es_ES.UTF-8";
    };
  */

  #systemd.user.startServices = "sd-switch";
  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  home.stateVersion = "25.11";
}
