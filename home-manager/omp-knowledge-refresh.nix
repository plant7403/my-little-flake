# Keeps the pi-knowledge repo KB fresh from one process; replaces per-session watchers
{ lib, pkgs, ... }:

{
  systemd.user.services.omp-knowledge-refresh = {
    Unit.Description = "Refresh omp pi-knowledge repo knowledge base";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.nodejs_24}/bin/node ${./config/omp-knowledge-refresh.mjs}";
      Environment = [
        "PI_KNOWLEDGE_DIR=%h/.omp/knowledge"
        "PI_KNOWLEDGE_MODEL_CACHE_DIR=%h/.pi/knowledge/models"
        "PI_KNOWLEDGE_NODE_PATH=${pkgs.nodejs_24}/bin/node"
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
      # Rebuild eval peaks at 5-9 GB on a 15 GB box; indexing alongside it forces swap storms.
      # A running oneshot reports "activating", which `is-active --quiet` treats as inactive, so match the printed state.
      ExecCondition = "${pkgs.bash}/bin/bash -c '! ${pkgs.systemd}/bin/systemctl is-active nixos-rebuild-agent.service | ${pkgs.gnugrep}/bin/grep -qx -e active -e activating'";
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
