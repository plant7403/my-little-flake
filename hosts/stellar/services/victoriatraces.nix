{ lib, ... }:
{
  services.victoriatraces = {
    enable = true;
    retentionPeriod = "2d";
    listenAddress = "127.0.0.1:10428";
    extraOptions = [ "-loggerLevel=WARN" ];
  };

  # On-demand: start with the rest of the observability stack.
  systemd.services.victoriatraces.wantedBy = lib.mkForce [ ];
}
