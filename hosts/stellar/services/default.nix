# TODO - Same with immortal's default
{ inputs, ... }:
{
  imports = [
    #./../../common/global/hardening.nix
    #./../../common/global/ssh.nix
    #./syncthing.nix
    #./impermanence.nix
    #./../../common/optional/flatpaks.nix
    #./../../common/optional/nix-flatpak.nix
    ./grafana-dash.nix
    ./grafana-logs.nix
    ./grafana-metrics.nix
    ./dashy.nix
    # ip-rotator proxy (:8000) + WARP rotation loop (:8001): units from the ip-rotator flake.
    inputs.ip-rotator.nixosModules.default
  ];
}
