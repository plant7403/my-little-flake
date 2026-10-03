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
      # secrets = {};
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
  # Only force-disable GPG when there is no age key (age path is then the
  # sole backend). When the age key exists, environment.SOPS_GPG_EXEC=true
  # above must survive so GPG fallback keeps working (my-little-flake-e3e).
  systemd.user.services.sops-nix.Service.Environment = lib.mkIf (!key_exists) [
    "SOPS_GPG_EXEC=${pkgs.coreutils}/bin/false"
  ];
  home.packages = with pkgs; [
    sops
    # q4bd.3: on PATH so sops CLI decrypt finds the plugin once the USER
    # identity (~/.config/sops/age/keys.txt) becomes plugin-backed. Host
    # decrypt path (sops.age.sshKeyPaths) intentionally untouched — a
    # touch-gated host identity would break passless rebuilds + autoUpgrade.
    age-plugin-yubikey
  ];
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
      ".config/sops/age/keys.txt"

      # Second age identity, used ONLY by the sops-mcp MCP server
      # (public half hardcoded in home-manager/opencode.nix:6). sops-mcp
      # reads the private half from the SOPS_AGE_KEY env var, never from
      # a path, so this file is the human escrow copy. It is not a
      # recipient in .sops.yaml, but losing it while the public key stays
      # in git leaves a silently dead MCP identity that can only be
      # revived by regenerating a keypair and rebuilding.
      ".config/sops-mcp-age-key.txt"
    ];
  };
}
