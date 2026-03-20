{
  inputs,
  pkgs,
  osConfig,
  ...
}:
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
