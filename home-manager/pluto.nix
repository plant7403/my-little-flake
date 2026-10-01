# pluto home-manager variant — minimal headless base for the Pi 4B.
#
# Deliberately NOT home.nix: that pulls ./desktop (firefox/chromium/
# obsidian/…) plus chaotic — wrong weight for a headless Pi and unevaluated
# on aarch64. This variant wires the full-stack basics only (sops secrets
# via ./sops.nix, keyed off secrets/pluto/secrets.yaml through
# osConfig.networking.hostName) plus core CLI config. Grow it by importing
# more from ./core as the Pi takes on jobs.
{
  outputs,
  inputs,
  pkgs,
  ...
}:
{
  imports = [
    ./sops.nix
    ./core/git.nix
    ./core/ssh.nix
    ./core/direnv.nix
    ./core/zsh.nix
    inputs.direnv-instant.homeModules.direnv-instant
  ]
  ++ builtins.attrValues outputs.homeManagerModules;

  # direnv-instant's tmux integration test (blocking_envrc_calls_tmux)
  # needs a live tmux and fails under qemu-user cross builds
  # ("watch pane never appeared"). The native x86_64 build on stellar
  # still runs checks; skip them only for the Pi image.
  programs.direnv-instant.package =
    (pkgs.callPackage "${inputs.direnv-instant.outPath}/default.nix" { }).overrideAttrs
      {
        doCheck = false;
      };

  home = {
    username = "inti";
    homeDirectory = "/home/inti";
    stateVersion = "25.11";
  };

  programs.home-manager.enable = true;
}
