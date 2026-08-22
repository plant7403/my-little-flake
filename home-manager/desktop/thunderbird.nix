{pkgs,...}:{
  programs.thunderbird = {
    enable = true;
    profiles.default.isDefault = true;
    nativeMessagingHosts = [pkgs.thunderbird-cli-bridge];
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
