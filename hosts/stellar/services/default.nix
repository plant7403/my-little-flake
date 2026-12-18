# TODO - Same with immortal's default
{ ... }:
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
    ./victoriatraces.nix
    ./dashy.nix
    ./forgejo-runner.nix
  ];
}
