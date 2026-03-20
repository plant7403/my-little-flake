{ pkgs, ... }:
{
  programs.rbw = {
    enable = true;
    settings = {
      email = "sensitive_ranging@getgoogleoff.me";
      identity_url = "https://passwords.pak.academy/identity";
      base_url = "https://passwords.pak.academy/";
      ui_url = "https://passwords.pak.academy/";
      notifications_url = "https://passwords.pak.academy/notifications";
      pinentry = pkgs.pinentry-curses;
    };
  };

  home.persistence."/persist" = {
    # blocksort
    directories = [

      ".local/share/rbw"

    ];
    # blocksort
    files = [

    ];
  };

}
