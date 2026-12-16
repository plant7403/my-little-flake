{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Brave loads the omp relay extension and permits its debugger use only with these
  # command-line flags; without them the extension is dropped on every launch.
  ompRelayExtension = "${config.home.homeDirectory}/.omp/browser-relay/extension";
  braveArgs = [
    "--enable-logging=stderr"
    "--ignore-gpu-blocklist"
    "--load-extension=${ompRelayExtension}"
    "--silent-debugger-extension-api"
  ];
in
{
  programs.chromium.commandLineArgs = braveArgs;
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

  # omp browser relay on 9224: the extension connects here; omp's browser prelude uses it.
  systemd.user.services.omp-browser-relay = {
    Unit.Description = "omp browser relay (Brave extension endpoint)";
    Service = {
      ExecStart = "${pkgs.oh-my-pi}/bin/omp browser-relay --port 9224";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "default.target" ];
  };

  # Opens Brave at graphical login with the relay flags, so omp's relay has a browser to
  # attach to without a manual launch. omp cannot spawn Brave itself when the relay is down.
  systemd.user.services.brave-origin = {
    Unit = {
      Description = "Brave Origin with the omp relay extension";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.brave-origin}/bin/brave-origin ${lib.escapeShellArgs braveArgs}";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Brave loads ~/.omp/browser-relay/extension, which only `omp browser-relay install`
  # writes. Run it on every switch so the extension always matches this omp build.
  home.activation.ompBrowserRelayInstall = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    $DRY_RUN_CMD ${pkgs.oh-my-pi}/bin/omp browser-relay install >/dev/null \
      || echo "ompBrowserRelayInstall: install failed; rerun: omp browser-relay install" >&2
  '';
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
