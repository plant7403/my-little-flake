{ config, pkgs, ... }:
{
  # Forgejo Actions runner for git.disroot.org (picks up Disroot queued jobs).
  # Registration token: secrets/stellar/secrets.yaml -> forgejo.runner
  # (obtain from Disroot repo settings -> Actions -> Runners).
  sops.secrets."forgejo/runner" = {
    sopsFile = ../../../secrets/stellar/secrets.yaml;
  };

  services.gitea-actions-runner.instances.disroot = {
    # Disabled 2026-12-25: runner registration/ping to git.disroot.org fails
    # (404 "unimplemented") with the stored registration token (reproduced
    # with gitea-actions-runner 6.2.0 and forgejo-runner 13.3.0). Re-enable
    # only with a valid Forgejo runner UUID+token pair (see
    # services.forgejo-runner migration notes) or a working registration token.
    enable = false;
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

  # DynamicUser services keep real state in /var/lib/private; /var/lib/gitea-runner is a symlink.
  environment.persistence."/persist".directories = [
    "/var/lib/private/gitea-runner"
  ];
}
