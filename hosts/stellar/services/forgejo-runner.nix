{ config, pkgs, ... }:
{
  # Forgejo Actions runner for git.disroot.org (picks up Disroot queued jobs).
  # Registration token: secrets/stellar/secrets.yaml -> forgejo.runner
  # (obtain from Disroot repo settings -> Actions -> Runners).
  sops.secrets."forgejo/runner" = {
    sopsFile = ../../../secrets/stellar/secrets.yaml;
  };

  services.gitea-actions-runner.instances.disroot = {
    enable = true;
    name = "stellar-disroot";
    url = "https://git.disroot.org";
    tokenFile = config.sops.secrets."forgejo/runner".path;
    labels = [
      "ubuntu-latest:host"
      "native:host"
    ];
    hostPackages = with pkgs; [
      bash
      coreutils
      curl
      gawk
      gitMinimal
      gnused
      nodejs
      wget
      nix
      cachix
    ];
  };

  # Runner state/registration survives impermanence.
  environment.persistence."/persist".directories = [
    "/var/lib/gitea-runner"
  ];
}
