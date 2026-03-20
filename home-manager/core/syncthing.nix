{
  modules.syncthing.enable = true;

  home.persistence."/persist" = {
    # blocksort
    directories = [
      ".local/state/syncthing"
      "Sync"
      "Pictures"
      "Music"
      "Campus"
      "DCIM"
      "Documents"
    ];
    files = [

    ];
  };
}
