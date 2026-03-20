{
  modules.syncthing.enable = true;

  home.persistence."/persist" = {
    # blocksort
    directories = [
      ".local/state/syncthing"
      ".config/syncthingtray.ini"

    ];
    files = [

    ];
  };
}
