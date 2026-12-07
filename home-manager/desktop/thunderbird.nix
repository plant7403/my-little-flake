{ pkgs, ... }:
let
  # Birdtray substitutes %NEW% in advanced/runProcessOnChange. Write the
  # integer to a fixed file so the Noctalia widget never parses Mork itself.
  birdtrayUnreadHook = pkgs.writeShellScriptBin "birdtray-unread-hook" ''
    set -euo pipefail
    count="''${1:-}"
    [[ "$count" =~ ^[0-9]+$ ]] || exit 1
    dir=/home/inti/.local/state/noctalia
    mkdir -p "$dir"
    tmp="$dir/birdtray-unread.tmp"
    printf '%s\n' "$count" > "$tmp"
    mv -f "$tmp" "$dir/birdtray-unread"
  '';
in
{
  # # # # # # #
  # # you can do it
  # # # # # # #

  home.packages = with pkgs; [
    python3
    birdtray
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
      # cost nothing when inert. Tray unread badges come from Birdtray's
      # StatusNotifierItem, not Thunderbird (no SNI on Linux).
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

  # Birdtray reads Thunderbird's Mork files directly: no extension or native
  # messaging host is involved. Both IMAP inboxes are watched.
  home.file.".config/birdtray-config.json".text = builtins.toJSON {
    accounts = [
      {
        path = "/home/inti/.thunderbird/default/ImapMail/disroot.org/INBOX.msf";
        color = "#e01b24";
      }
      {
        path = "/home/inti/.thunderbird/default/ImapMail/imap.purelymail.com/INBOX.msf";
        color = "#3584e4";
      }
    ];
    "common/defaultcolor" = "#0000FF";
    "common/notificationfontweight" = 50;
    "advanced/notificationfontminsize" = 4;
    "advanced/notificationfontmaxsize" = 512;
    "common/showunreademailcount" = true;
    "common/showDialogIfNoAccountsConfigured" = false;
    "advanced/updateOnStartup" = false;
    hasReadInstallConfig = true;
    "advanced/runProcessOnChange" = "${birdtrayUnreadHook}/bin/birdtray-unread-hook %NEW%";
  };

  systemd.user.services.birdtray = {
    Unit = {
      Description = "Birdtray Thunderbird mail notifier";
      After = [ "graphical-session.target" "thunderbird.service" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.birdtray}/bin/birdtray";
      Restart = "on-failure";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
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
      # Retired companion bridge files, kept on disk by user request.
      ".local/share/noctalia-thunderbird-companion"
    ];
    files = [
    ];
  };
}
