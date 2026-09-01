{
  pkgs,
  config,
  lib,
  #sops-nix,
  ...
}:
#with lib;
let
  cfg = config.modules.syncthing;

  all_devices = [
    # "immortal"
    "stellar"
    #"horizon"
    "pixel8"
    "pixel6"
  ];
in
{
  options = {
    modules.syncthing = {
      enable = lib.mkEnableOption "service";
    };
  };
  config = lib.mkIf cfg.enable {
    services.syncthing = {
      #allProxy = "socks5://address.com:1234";
      cert = config.sops.secrets."syncthing/cert".path;
      enable = true;
      #extraOptions = [ "--test" ];
      #guiAddress = "127.0.0.1:8384";
      key = config.sops.secrets."syncthing/key".path;
      overrideDevices = true;
      overrideFolders = true;
      guiCredentials.username = "inti";
      guiCredentials.passwordFile = config.sops.secrets."syncthing/password".path;
      settings = {
        devices = {
          # immortal = {
          #   id = "HOYMAKE-ZN44TBY-LVD5YVO-ML57TIP-Z2HDDLO-BB5OSBM-XYD43WX-DOPPZAJ";
          # };
          stellar = {
            id = "CA3XBIH-S6U2TFK-LX5VJBS-SMZXGSI-2UM6PO2-AN4MM4J-2NLKLQL-UKEO7Q6";
          };
          /*
            horizon = {
              id = "test";
            };
          */
          pixel8 = {
            id = "7P6BQPS-7YTEVSE-MIQAPVV-J4NKQW4-57AYHPR-4SN5DZ4-MNWP7WB-KPBTNAH";
          };
          pixel6 = {
            id = "6JHCNHN-KJ3AEVM-GH6GYAA-F3M4E4N-2GQL7X5-26L36YQ-6F5D52A-WCL3DA5";
          };

        };
        folders = {
          "Documents" = {
            id = "Documents";
            devices = all_devices;
            path = "~/Documents";

          };
          "Music" = {
            id = "Music";
            devices = all_devices;
            path = "~/Music";

          };
          "Pictures" = {
            id = "Pictures";
            devices = all_devices;
            path = "~/Pictures";

          };
          "42" = {
            id = "42";
            devices = all_devices;
            path = "~/42";
          };
          "Sync" = {
            id = "Sync";
            devices = all_devices;
            path = "${config.home.homeDirectory}/Sync";
          };

          ".Secret" = {
            id = ".Secret";
            devices = all_devices;
            path = "${config.home.homeDirectory}/.Secret";
          };
          ".DecSync" = {
            id = ".DecSync";
            devices = all_devices;
            path = "~/.DecSync";
          };
          "DCIM" = {
            id = "DCIM";
            devices = [
              "pixel8"
              "stellar"
            ];
            path = "${config.home.homeDirectory}/DCIM";
          };
        };
        options = {
          #limitBandwidthInLan = null;
          #localAnnounceEnabled = null;
          #localAnnouncePort = null;
          #maxFolderConcurrency = null;
          relaysEnabled = true;
          urAccepted = -1;
        };
      };
      #tray.command = "";
      # tray.enable = true;
      # tray.package = pkgs.syncthingtray;
    };
    sops.secrets."syncthing/cert" = { };
    sops.secrets."syncthing/key" = { };
    sops.secrets."syncthing/password" = {
      sopsFile = ./../../home-manager/secrets/common.yaml;
    };
    systemd.user.services.syncthing = {
      Unit = {
        After = [
          "sops-nix.service"
          "graphical-session.target"
        ];
        Requires = [
          "sops-nix.service"
        ];
      };
    };

    /*
      Service = {
        ExecStart = "${pkgs.writeShellScript "watch-store" ''
          #!/run/current-system/sw/bin/bash
          ATTIC_TOKEN=$(cat ${config.sops.secrets.attic_auth_token.path})
          ${pkgs.attic}/bin/attic login prod https://majiy00-nix-binary-cache.fly.dev $ATTIC_TOKEN
          ${pkgs.attic}/bin/attic use prod
          ${pkgs.attic}/bin/attic watch-store prod:prod
        ''}";
      };
    */
  };

}
