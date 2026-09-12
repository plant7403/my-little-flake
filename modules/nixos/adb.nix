{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.modules.adb;
in
{
  options.modules.adb = {
    enable = mkEnableOption "deterministic per-session adb server starter (avoids fork race)";
  };

  config = mkIf cfg.enable {
    # NOTE: `programs.adb.enable` no longer exists in nixos-unstable
    # (systemd >= 258 handles adb uaccess rules automatically; the option
    # errors at evaluation). The android-tools binary stays in
    # modules/system/system.nix systemPackages; do not duplicate it here,
    # and do not reference the (also removed) `adbusers` group.

    # Single deterministic adb server starter, ordered before the noctalia
    # shell. Noctalia's phone-operate plugin polls `adb devices` at startup;
    # each adb client auto-forks a server when none is listening, and two
    # concurrent forks race on tcp:5037 — the loser FATAL-aborts
    # ("could not install *smartsocket* listener: Address already in use",
    # main.cpp:161), producing the `Process 5159 (adb) dumped core` noise
    # (coredump 2026-09-09 05:07:15, PID 5159). With the server already up
    # before noctalia starts, clients connect instead of forking: no race.
    systemd.user.services.adb-server = {
      description = "Android Debug Bridge server (single starter before noctalia)";

      wantedBy = [ "graphical-session.target" ];
      before = [ "noctalia.service" ];
      partOf = [ "graphical-session.target" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.android-tools}/bin/adb start-server";
        ExecStop = "${pkgs.android-tools}/bin/adb kill-server";
      };
    };
  };
}
