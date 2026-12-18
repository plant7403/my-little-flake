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
    # Dark mode (Chromium built-in; darkens UI + web contents).
    "--force-dark-mode"
    # Dark mode + aggressive tab freezing (keep only last 3 tabs unfrozen).
    "--enable-features=WebContentsForceDark,WebUIDarkMode,TouchpadOverscrollHistoryNavigation,InfiniteTabsFreezing:num_protected_tabs/3"
    # Wayland/niri.
    "--ozone-platform-hint=auto"
    # Less Brave promo/bloat surface.
    "--disable-features=BraveRewards,BraveWallet,BraveVPN,BraveAIChat,BraveTalk,AIChat"
  ];
in
{
  programs.chromium.commandLineArgs = braveArgs;
  programs.chromium.dictionaries = [ pkgs.hunspellDictsChromium.en_US ];
  programs.chromium.enable = true;
  programs.chromium.extensions = [
    { id = "oboonakemofpalcgghocfoadofidjkkk"; } # KeePassXC-Browser
  ];
  #programs.chromium.finalPackage = pkgs.ungoogled-chromium;
  #programs.chromium.nativeMessagingHosts
  programs.chromium.package = pkgs.brave-origin;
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

  home.persistence."/persist" = {
    directories = [
      ".config/BraveSoftware"
    ];
    files = [
    ];
  };
}
