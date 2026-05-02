{
  inputs,
  pkgs,
  osConfig,
  lib,
  config,
  ...
}:
let
  age_key = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
  key_exists = (builtins.pathExists age_key);
in
{
  imports = [
    inputs.sops-nix.homeManagerModules.sops
  ];

  sops = lib.mkMerge [
    # Default
    (lib.mkIf true {
      /*
        gnupg = {
        home = "~/.gnupg";
        sshKeyPaths = [ ];
        };
      */
      defaultSopsFile = ./secrets/${osConfig.networking.hostName}/secrets.yaml; # ${config.networking.hostname}
      defaultSopsFormat = "yaml";
      secrets = {
      };
    })

    # With the key
    (lib.mkIf key_exists {
      age.keyFile = age_key;
      environment.SOPS_GPG_EXEC = "/usr/bin/env true";
    })

    # Without the key
    (lib.mkIf (!key_exists) {
      gnupg.home = "${config.home.homeDirectory}/.gnupg";
    })
  ];
  #ssystemd.user.services.sops-nix.Service.Environment = lib.mkForce [
  #s  "SOPS_GPG_EXEC=${pkgs.coreutils}/bin/false"
  #s];
  home.packages = with pkgs; [
    sops
  ];
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
      ".config/sops/age/keys.txt"
    ];
  };
}
