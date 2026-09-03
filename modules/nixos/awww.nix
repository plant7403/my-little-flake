{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
with lib;
let
  cfg = config.modules.awww;
in
{
  options.modules.awww = {
    enable = mkEnableOption "awww - efficient animated wallpaper daemon for Wayland (wlr-layer-shell)";

    package = mkPackageOption pkgs "awww" { };

    extraArgs = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [
        "--format"
        "bgr"
      ];
      description = "Extra arguments appended verbatim to `awww-daemon` ExecStart.";
    };
  };

  config = mkIf cfg.enable {
    # Ships both binaries (`awww` client + `awww-daemon`) from nixpkgs; no vendoring needed.
    environment.systemPackages = [ cfg.package ];

    # NOTE: noctalia draws image wallpapers through its own setWallpaper IPC
    # (mpvpaper is video-only) — it has no external-daemon backend. Running
    # awww-daemon while noctalia wallpaper is active means both draw the
    # background layer and one covers the other. Drive wallpapers via
    # `awww img` (scripts, timed switching) or turn noctalia wallpaper off.
    systemd.user.services.awww-daemon = {
      description = "awww wallpaper daemon (Wayland layer-shell)";
      documentation = [ "https://codeberg.org/LGFae/awww" ];
      after = [
        "graphical-session.target"
        "niri.service"
      ];
      wants = [ "graphical-session.target" ];
      wantedBy = [
        "graphical-session.target"
        "niri.service"
      ];
      partOf = [ "graphical-session.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${getExe' cfg.package "awww-daemon"} ${utils.escapeSystemdExecArgs cfg.extraArgs}";
        Restart = "always";
        RestartSec = "3s";
      };
    };
  };
}
