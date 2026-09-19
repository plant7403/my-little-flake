{ pkgs, ... }:
{
  programs.chromium.commandLineArgs = [
    "--enable-logging=stderr"
    "--ignore-gpu-blocklist"
  ];
  programs.chromium.dictionaries = [ pkgs.hunspellDictsChromium.en_US ];
  programs.chromium.enable = true;
  /*
    programs.chromium.extensions.*.crxPath
    programs.chromium.extensions.*.id
    programs.chromium.extensions.*.updateUrl
    programs.chromium.extensions.*.version
  */
  #programs.chromium.finalPackage = pkgs.ungoogled-chromium;
  #programs.chromium.nativeMessagingHosts
  programs.chromium.package = pkgs.brave-origin;
  # Chromium for Playwright MCP automation (CDP endpoint, no root install).
  # Brave remains the user browser; this headless chromium is for automation only.
  home.packages = with pkgs; [ chromium ];

  # User service exposing CDP on localhost:9222 for Playwright MCP.
  # Opencode's playwright MCP connects via --cdp-endpoint http://localhost:9222
  # (see home-manager/opencode.nix). Auto-starts with graphical session;
  # disable with `systemctl --user disable chromium-cdp` if not needed.
  systemd.user.services.chromium-cdp = {
    Unit = {
      Description = "Chromium CDP for Playwright MCP";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.chromium}/bin/chromium --headless=new --remote-debugging-port=9222 --no-first-run --disable-dev-shm-usage --no-sandbox";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
  /*
    home.packages = with pkgs; [
      ungoogled-chromium
    ];
  */

  home.persistence."/persist" = {
    directories = [
      ".config/BraveSoftware"
    ];
    files = [
    ];
  };
}
