{
  config,
  pkgs,
  lib,
  ...
}:
{
  #  imports = [inputs.sops-nix.nixosModules.sops];
  # This will add secrets.yml to the nix store
  # You can avoid this by adding a string to the full path instead, i.e.
  # sops.defaultSopsFile = "/root/.sops/secrets/common.yaml";
  sops.defaultSopsFile = ./../../secrets/stellar/secrets.yaml;
  # This will automatically import SSH keys as age keys
  sops.age.sshKeyPaths = [ "/persist/var/lib/nixos/ssh_host_ed25519_key" ];
  # This is using an age key that is expected to already be in the filesystem
  # This will generate a new key if the key specified above does not exist
  sops.age.generateKey = true;
  # This is the actual specification of the secrets.
  #sops.secrets.example-key = {};
  sops.age.keyFile = "/persist/var/lib/sops-nix/keys.txt";
  #systemd.user.services.sops-nix.environment = lib.mkForce [
  #  "SOPS_GPG_EXEC=${pkgs.coreutils}/bin/false"
  #];

  systemd.services.sops-hack = {
    wantedBy = [ "multi-user.target" ];
    after = [ "sops-install-secrets.service" ];
    serviceConfig = {
      ExecStart = ''
        /run/current-system/activate
      '';
      Type = "oneshot";
      Restart = "on-failure"; # because oneshot
      RestartSec = "10s";
      RestartSteps = "5";
      RestartMaxDelaySec = "160s";

    };
  };

  # oplire daemon API key (nested oplire/api-key in secrets.yaml) at fixed runtime path.
  sops.secrets."oplire/api-key" = {
    mode = "0440";
    group = "keys";
    path = "/run/secrets/oplire-api-key";
  };

  # oplire daemon env file (90u): KEY=value form for systemd EnvironmentFile,
  # rendered by sops-nix (root-only). The raw secret above stays for the
  # LoadCredential fallback + the user-space wrappers (claude-zen/hermes-zen/pi-zen).
  sops.templates."oplire-daemon-env" = {
    mode = "0400";
    path = "/run/secrets/oplire-daemon-env";
    content = ''
      OPLIRE_API_KEY=${config.sops.placeholder."oplire/api-key"}
    '';
  };

}
