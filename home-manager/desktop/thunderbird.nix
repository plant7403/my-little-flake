{ pkgs, ... }: {
  # # # # # # #
  # # you can do it
  # # # # # # #

  programs.thunderbird = {
    enable = true;
    profiles.default.isDefault = true;
    nativeMessagingHosts = [ pkgs.thunderbird-cli ];
  };


  home.persistence."/persist" = {
    directories = [
      ".config/.mozilla/thunderbird"
      ".thunderbird"
    ];
    files = [
    ];
  };
}
