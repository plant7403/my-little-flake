{ pkgs, ... }: {
  # # # # # # #
  # # you can do it
  # # # # # # #

  home.packages = with pkgs; [
    python3
  ];

  programs.thunderbird = {
    enable = true;
    # -bin (2026-10-01): Mozilla prebuilt 156.0, same release family as the
    # source build (156.0.1) so the persisted profile is safe. Avoids the
    # 30-60min source compile (and its cache-miss risk) on fresh nixpkgs revs.
    package = pkgs.thunderbird-bin;
    profiles.default = {
      isDefault = true;
      # Start hidden in tray when the platform integration supports it.
      # Evidence (2026-09-10, Thunderbird 154.0 omni.ja): NO --tray/--minimize
      # CLI flag exists (full --help is 61 lines, none match); the only
      # in-app mechanism is the mail.closeToTray + mail.closeToTray.startInTray
      # pref pair consumed unconditionally by messenger.js _startInTray(), but
      # the Settings UI + pref registration are Windows-gated and Mozilla KB
      # "Close to tray starting in 154" documents it as Windows-only
      # (upstream ask: Bug 899913, still open). On Linux/Niri hideWindow() is
      # effectively a no-op, so these prefs are set for forward-compat (they
      # activate automatically if the Linux backend ever implements it) and
      # cost nothing when inert. Tray presence itself comes from the already
      # enabled mdj2812/thunderbird-companion Noctalia plugin (unread badge),
      # NOT from Thunderbird (it exposes no StatusNotifierItem on Linux).
      # Full "no foreground window steal" needs a niri window-rule
      # (open-focused=false lane) — deliberately NOT done here (niri.nix is
      # out of scope for this hunk); see .omo/notepads/tray-mix/.
      extraConfig = ''
        user_pref("mail.closeToTray", true);
        user_pref("mail.closeToTray.startInTray", true);
        // Skip the start page on launch: less foreground flash on login.
        user_pref("mailnews.start_page.enabled", false);
      '';
    };
    nativeMessagingHosts = [ ];
  };

  systemd.user.services.thunderbird = {
    Unit = {
      Description = "Thunderbird Mail";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.thunderbird-bin}/bin/thunderbird";
      Restart = "on-failure";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  home.persistence."/persist" = {
    directories = [
      ".thunderbird"
      ".local/share/noctalia-thunderbird-companion"
    ];
    files = [
    ];
  };
}
