{
  programs.direnv = {
    # config = "true";
    enable = true;
    enableZshIntegration = true;
    # mise.enable = true;
    nix-direnv.enable = true;
    silent = false;
    # stdlib = "true";
  };

  programs.direnv-instant.enable = true;

  home.persistence."/persist" = {
    directories = [
      ".local/share/direnv"
      ".config/direnv"
    ];
    files = [
    ];
  };
}
