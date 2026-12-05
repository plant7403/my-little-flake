{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.grain;
in
{
  options.modules.grain = {
    enable = lib.mkEnableOption "grain microVM daemon";
  };

  config = lib.mkIf cfg.enable {
    home-manager.users.inti.home.persistence."/persist".directories = [
      ".grain"
    ];

    systemd.services.grain = {
      description = "grain daemon";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];
      path = [
        pkgs.grain
        pkgs.qemu
      ];
      serviceConfig = {
        Type = "simple";
        User = "inti";
        Group = "users";
        Environment = [
          "HOME=/home/inti"
          "GRAIN_CHECK_UPDATES=0"
        ];
        ExecStart = "${pkgs.grain}/bin/grain up --fg";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };
}
