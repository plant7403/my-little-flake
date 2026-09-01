{ ... }: {
  # # # # # # #
  # # you can do it
  # # # # # # #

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
