{ pkgs, ... }:
{

  programs.firefoxpwa.enable = true;
  #programs.firefoxpwa.settings = "";
  programs.firefoxpwa.profiles = {
    /*
      "MAIN" = {
        name = "";
        settings = "";
        sites = {
          "CDFR" = {
            name = "MDN Web Docs";
            url = "https://developer.mozilla.org/";
            manifestUrl = "https://developer.mozilla.org/manifest.f42880861b394dd4dc9b.json";
            desktopEntry.icon = pkgs.fetchurl {
              url = "https://developer.mozilla.org/favicon-192x192.png";
              sha256 = "0p8zgf2ba48l2pq1gjcffwzmd9kfmj9qc0v7zpwf2qd54fndifxr";
            };
          };
        };
      };
    */
  };
  home.packages = with pkgs; [
    # firefoxpwa
  ];

  # Single-browser policy: LibreWolf (configured in firefox.nix) is the only
  # enabled browser. Firefox stays disabled so profiles and policies don't
  # double up and collide.
  programs.firefox.enable = false;

  # PWA host wiring for the remaining browser. firefox.nix owns
  # programs.librewolf.enable and its profiles; only extend nativeMessagingHosts
  # here (list options merge by concatenation).
  programs.librewolf.nativeMessagingHosts = [ pkgs.firefoxpwa ];
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
