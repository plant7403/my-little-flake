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

  home.persistence."/persist" = {
    directories = [
      ".thunderbird"
      ".local/share/noctalia-thunderbird-companion"
    ];
    files = [
    ];
  };
}
