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
      # No retry storm. ExecStart re-runs the ENTIRE system activation, so a
      # retry policy multiplies any transient failure into 5+ full
      # re-activations. Observed 2026-10-02: persist-files hit a path that was
      # a non-empty regular file before it became a mountpoint, exit 1, and the
      # retries produced 53 failed activations inside 36s (~12min wasted,
      # each re-applying firewall rules and restarting services). This unit is
      # WantedBy, never RequiredBy — one failure must not thrash boot.
      Restart = "no";

    };
  };

  # Exa API key for the coding tool (build-with-exa skill, rg76).
  # GATED 2026-09-21: secrets/common.yaml has no top-level `searx:` key
  # (only services/searx), so this decl fails the sops manifest build and
  # blocks EVERY switch. Owner: add via `sops secrets/common.yaml`:
  #   searx:
  #     exa_api_key: <from https://dashboard.exa.ai/api-keys>
  # then uncomment below + the EXA_API_KEY line. Same key also feeds the
  # SearXNG exaapi engine (modules/nixos/searx.nix v2, likewise gated).
  # Raw file: user-space shell fallback (zsh envExtra) + curl/SDK auth.
  # sops.secrets."searx/exa_api_key" = {
  #   sopsFile = ../../secrets/common.yaml;
  #   mode = "0440";
  #   group = "keys";
  #   path = "/run/secrets/exa-api-key";
  # };

  # opencode-web env file: KEY=value form for programs.opencode.web.environmentFile
  # (systemd EnvironmentFile). Group-readable so the user serve process can load it.
  # EXA line gated with the decl above (empty file = same as today: no EXA var).
  sops.templates."opencode-web-env" = {
    mode = "0440";
    group = "keys";
    path = "/run/secrets/opencode-web-env";
    content = ''
      # EXA_API_KEY=${"gated: uncomment with sops.secrets.searx/exa_api_key above"}
    '';
  };

}
