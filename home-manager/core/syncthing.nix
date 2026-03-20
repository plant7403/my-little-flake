{
  modules.syncthing.enable = true;

  home.persistence."/persist" = {
    # blocksort
    directories = [
      ".config/gsconnect/"
    ];
    files = [
      #".config/gsconnect/certificate.pem"
      #".config/gsconnect/private.pem"
    ];
  };
}
