# Keeps the pi-knowledge repo KB fresh from one process; replaces per-session watchers
{ lib, pkgs, ... }:

{
  systemd.user.services.omp-knowledge-refresh = {
    Unit.Description = "Refresh omp pi-knowledge repo knowledge base";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.nodejs_22}/bin/node ${./config/omp-knowledge-refresh.mjs}";
      Environment = [
        "PI_KNOWLEDGE_DIR=%h/.omp/knowledge"
        "PI_KNOWLEDGE_MODEL_CACHE_DIR=%h/.pi/knowledge/models"
        "PI_KNOWLEDGE_NODE_PATH=${pkgs.nodejs_22}/bin/node"
        "LD_LIBRARY_PATH=${
          lib.makeLibraryPath [
            pkgs.stdenv.cc.cc.lib
            pkgs.zlib
          ]
        }"
      ];
      Nice = 19;
      CPUWeight = 20;
      IOSchedulingClass = "idle";
      TimeoutStartSec = "2h"; # a from-scratch add took 17 min on this CPU
    };
  };

  systemd.user.timers.omp-knowledge-refresh = {
    Unit.Description = "Refresh omp pi-knowledge repo knowledge base";
    Timer = {
      OnActiveSec = "1min";
      OnUnitActiveSec = "15min";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
