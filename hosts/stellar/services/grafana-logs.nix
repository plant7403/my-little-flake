# victorialogs.nix
{
  config,
  lib,
  pkgs,
  systemSettings,
  userSettings,
  ...
}:

{
  # Default port: 9428
  services.victorialogs = {
    enable = true;
    extraOptions = [
      "-retentionPeriod=14d"
      "-memory.allowedPercent=40"
    ];
  };

  services.journald.upload = {
    enable = true;
    settings.Upload.URL = "http://localhost:9428/insert/journald";
  };

  # rfad: systemd-journal-upload flaps at switch time when victorialogs is
  # not up yet (exit 4 tripped the toplevel OnFailure). Order upload after
  # the local victorialogs sink and back off restarts.
  systemd.services.systemd-journal-upload = {
    after = [ "victorialogs.service" ];
    wants = [ "victorialogs.service" ];
    serviceConfig.RestartSec = lib.mkForce "10s";
  };
}
