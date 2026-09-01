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
      ".mozilla/native-messaging-hosts"
      ".local/share/noctalia-thunderbird-companion"
      ".local/state/noctalia"
    ];
    files = [
    ];
  };
}
