{
  programs.freetube.enable = true;
  programs.freetube.settings = {
    allowDashAv1Formats = true;
    checkForUpdates = false;
    defaultQuality = "1080";
    #baseTheme           = "catppuccinMocha";
  };
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
