{ pkgs, ... }: {
  # # # # # # #
  # # you can do it
  # # # # # # #

  home.packages = with pkgs; [
    python3
  ];

  programs.thunderbird = {
    enable = true;
    profiles.default.isDefault = true;
    nativeMessagingHosts = [ ];
  };

  systemd.user.services.thunderbird = {
    Unit = {
      Description = "Thunderbird Mail";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.thunderbird}/bin/thunderbird";
      Restart = "on-failure";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  home.persistence."/persist" = {
    directories = [
      ".thunderbird"
      ".local/share/noctalia-thunderbird-companion"
    ];
    files = [
    ];
  };
}
