{
  modules.syncthing.enable = true;

  home.persistence."/persist" = {
    # blocksort
    directories = [
      ".config/syncthing"
      ".local/state/syncthing"
      "Campus"
      "DCIM"
      "Documents"
      ".DecSync"
      "Music"
      "Pictures"
      "Sync"
      ".Secret"
    ];
    files = [

    ];
  };
}
