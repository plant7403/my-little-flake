# pluto home-manager variant — minimal headless base for the Pi 4B.
#
# Deliberately NOT home.nix: that pulls ./desktop (firefox/chromium/
# obsidian/…) plus chaotic — wrong weight for a headless Pi and unevaluated
# on aarch64. This variant wires the full-stack basics only (sops secrets
# via ./sops.nix, keyed off secrets/pluto/secrets.yaml through
# osConfig.networking.hostName) plus core CLI config. Grow it by importing
# more from ./core as the Pi takes on jobs.
{ outputs, inputs, ... }:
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

  home = {
    username = "inti";
    homeDirectory = "/home/inti";
    stateVersion = "25.11";
  };

  programs.home-manager.enable = true;
}
