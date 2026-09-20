# victorialogs.nix
{
  config,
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
}
