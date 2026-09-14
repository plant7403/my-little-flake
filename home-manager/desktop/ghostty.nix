{
  lib,
  pkgs,
  ...
}:
{
  # Palette comes from stylix metheme (modules/nixos/stylix.nix). Only
  # transparency-related keys are forced manually on top so the stylix
  # opacity.terminal value can't override them.
  stylix.targets.ghostty.enable = true;

  programs.ghostty = {
    clearDefaultKeybinds = false;
    enable = true;
    enableZshIntegration = true;
    # installVimSyntax = true;
    settings = {
      #theme = "catppuccin-mocha";
      # max_scrollbapck = 10000000
      font-size = 12;
      background = lib.mkForce "000000";
      foreground = lib.mkForce "fafafa";
      keybind = [
        #"ctrl+h=goto_split:left"
        #"ctrl+l=goto_split:right"
        "ctrl+z=close_surface"
        #"ctrl+d=new_split:right"
      ];
      quit-after-last-window-closed = true;
      quit-after-last-window-closed-delay = "15m";

      # jfo (ghostty-close-deadlock, 1.3.1, Niri/Wayland): upstream
      # ghostty-org/ghostty discussion #13091 — with gtk-single-instance=true
      # all windows share one process, and closing one surface can wedge the
      # io/io-reader threads (main->pthread_join(io)->pthread_join(io-reader)
      # ->futex park, 0% CPU, kill -9 required). Separate process per window
      # makes close-one-freeze-others structurally impossible. This pins the
      # already-effective default so rebuilds/upgrades cannot regress it.
      # NOTE: the nixpkgs .desktop/dbus files ship
      # Exec=ghostty --gtk-single-instance=true (CLI beats config file), so
      # the launcher path is covered by the user desktop override below.
      gtk-single-instance = "false";

      mouse-shift-capture = "true";

      # Transparency
      # background-blur-radius = 0;
      link-previews = true;
      window-show-tab-bar = "never";
      # Transparency now owned by stylix opacity.terminal (was: manual 0.45
      # matching alacritty opacity 0.45 in home-manager/stellar.nix);
      # palette still comes from stylix.
      # 7vu (ghostty GPU stall, Niri/Wayland): the intermittent whole-window
      # freeze (visuals + input) tracks the GPU compositing path. The real
      # Linux mitigation is alpha-blending=linear below (native blends in the
      # OS native space and can stall the niri frame loop). NOTE:
      # window-colorspace is macOS-only upstream (ignored on GTK/Linux —
      # absent from `ghostty +show-config` on 1.3.1), so it is NOT set here;
      # a previous revision pinned it thinking it helped on Linux. Evidence:
      # sweep/2026-09-14.
      alpha-blending = "linear";
      # Niri hardening (upstream ghostty-org/ghostty#10720): GTK background
      # blur without an explicit blur region makes Niri blur the entire
      # window including the CSD shadow region. We run opacity without blur,
      # so pin it off explicitly (canonical key; background-blur-radius is
      # a compat alias) rather than relying on the default.
      background-blur = 0;
      window-padding-x = 15;
      window-padding-y = 15;
      window-padding-balance = true;
      # selection-clear-on-copy = true;
      notify-on-command-finish = "unfocused";
      notify-on-command-finish-action = "notify";
      desktop-notifications = true;
      minimum-contrast = 3;
      app-notifications = [
        "no-clipboard-copy"
      ];
    };

    systemd.enable = true;
  };

  # jfo: shadow the nixpkgs desktop entry (Exec=ghostty
  # --gtk-single-instance=true, DBusActivatable=true) so fuzzel/launcher and
  # xdg-terminal-exec spawns also get one-process-per-window. User-local entry
  # wins over /etc/profiles for launchers. Declarative via home.file, so no
  # home.persistence entry is needed (regenerated each rebuild).
  home.file.".local/share/applications/com.mitchellh.ghostty.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Ghostty
    Comment=A fast, feature-rich, and cross-platform terminal emulator
    TryExec=ghostty
    Exec=ghostty
    # Task 11 (stellar-5-track): absolute store-shipped icon path. The
    # `com.mitchellh.ghostty` name never resolved (Task 10 audit: absent from
    # system hicolor, per-user profile, and ~/.local/share/icons — HM links the
    # package binary but not its share/icons into any profile icon dir).
    Icon=/home/inti/.local/share/icons/hicolor/256x256/apps/com.mitchellh.ghostty.png
    Categories=System;TerminalEmulator;
    Terminal=false
    StartupWMClass=com.mitchellh.ghostty
    DBusActivatable=false
    X-TerminalArgExec=-e
  '';

  # Task 11 (stellar-5-track): ship the real Ghostty icon into the user icon
  # dir. Source is the nixpkgs package's own hicolor icon (proven to exist in
  # the live store); the absolute Icon= path above points here. Tracked via
  # pkgs.ghostty so icon follows package updates.
  home.file.".local/share/icons/hicolor/256x256/apps/com.mitchellh.ghostty.png".source =
    "${pkgs.ghostty}/share/icons/hicolor/256x256/apps/com.mitchellh.ghostty.png";
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
