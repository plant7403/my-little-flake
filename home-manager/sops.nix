{
  inputs,
  pkgs,
  osConfig,
  ...
}:
let   age_key = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
  key_exists = (builtins.pathExists age_key);;
in
{
  imports = [
    inputs.sops-nix.homeManagerModules.sops
  ];

  sops = {
    gnupg = {
      home = "~/.gnupg";
      sshKeyPaths = [ ];
    };
    #defaultSymlinkPath = "/run/user/1000/secrets";
    #defaultSecretsMountPoint = "/run/user/1000/secrets.d";
    defaultSopsFile = ./secrets/${osConfig.networking.hostName}/secrets.yaml; # ${config.networking.hostname}
    #defaultSopsFormat = "yaml";
    #age.keyFile = ~/.config/sops/age/keys.txt;
  };
    sops = lib.mkMerge [
    # Default
    (lib.mkIf true {
      defaultSopsFile = ../secrets/secrets.yaml;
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
