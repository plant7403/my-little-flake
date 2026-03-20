{
  programs.thunderbird = {
    enable = true;
    profiles.default.isDefault = true;
  };
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
