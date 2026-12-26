{
  config,
  pkgs,
  ...
}:
{
  # Pocket ID (passkey-only OIDC IdP): loopback-only; later Cloudflare
  # tunnel will route https://id.meowmrr.space -> 127.0.0.1:1411.
  # APP_URL must stay the final public origin from day one (passkeys bind to it).
  sops.secrets."pocket-id-encryption-key" = {
    sopsFile = ../secrets/common.yaml;
    key = "pocket-id/encryption_key";
    mode = "0400";
  };

  systemd.user.services.pocket-id = {
    Unit = {
      Description = "Pocket ID: passkey-only OIDC IdP (loopback)";
      After = [ "default.target" ];
    };
    Service = {
      WorkingDirectory = "%h/.local/share/pocket-id";
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p %h/.local/share/pocket-id";
      ExecStart = "${pkgs.bash}/bin/sh -c 'ENCRYPTION_KEY=\"$(cat ${
        config.sops.secrets."pocket-id-encryption-key".path
      })\" exec ${pkgs.pocket-id}/bin/pocket-id'";
      Environment = [
        "APP_URL=https://id.meowmrr.space"
        "HOST=127.0.0.1"
        "PORT=1411"
      ];
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
