{
  pkgs,
  config,
  lib,
  ...
}:
{
  imports = [ ./gtk-dconf.nix ];

  home.packages = with pkgs; [
    # GNOME Shell extensions purged 2026-09-19 (Niri is the compositor now).
    # See gtk-dconf.nix header for what was deliberately dropped.
    file-roller

    gst_all_1.gstreamer
    gst_all_1.gst-libav
    gst_all_1.gstreamermm
    gst_all_1.gst-devtools
    gst_all_1.gst-plugins-rs
    gst_all_1.gst-plugins-bad
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-ugly
    gst_all_1.gst-plugins-base
    gst_all_1.gst-editing-services
    socat
    # dconf2nix
  ];
  home.sessionVariables.GST_PLUGIN_SYSTEM_PATH_1_0 =
    lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0"
      [
        pkgs.gst_all_1.gst-plugins-base
        pkgs.gst_all_1.gst-plugins-good
        pkgs.gst_all_1.gst-plugins-bad
        pkgs.gst_all_1.gst-plugins-ugly
        pkgs.gst_all_1.gst-plugins-rs
        pkgs.gst_all_1.gst-libav
      ];
  # klj5: polkit agent for niri/noctalia sessions. Noctalia's built-in
  # agent (shell.polkit_agent=true) never registers on the bus, so pkexec
  # challenges (e.g. noctalia-greeter-apply-appearance sync) fell back to
  # the helper and died with 'conversation failed' / 'Request dismissed'.
  services.polkit-gnome.enable = true;

  xdg.desktopEntries.nemo = {
    name = "Nemo";
    exec = "${pkgs.nemo-with-extensions.override { extensions = [ pkgs.nemo-fileroller ]; }}/bin/nemo";
  };
  gtk.gtk3 = {
    bookmarks = [
      "file://${config.xdg.userDirs.download}"
      "file://${config.xdg.userDirs.documents}"
      "file://${config.home.homeDirectory}/.Secret"
      "file://${config.xdg.userDirs.music}"
      "file://${config.xdg.userDirs.pictures}"
      "file://${config.home.homeDirectory}/Sync"
      "file://${config.home.homeDirectory}/DCIM"
      "file://${config.home.homeDirectory}/Projects"
      "file://${config.home.homeDirectory}/Pak-Unity"
    ]; # NOTE (my-little-flake-2dh1): URIs resolve via xdg.userDirs/homeDirectory
    # (English paths by design); display-name localization happens at the
    # file-manager layer, so there is nothing to translate here. Do NOT
    # rename dirs to localize — it breaks XDG expectations.
  };

  programs.sftpman.enable = true;
  dconf = {
    settings = {
      "org/cinnamon/desktop/applications/terminal" = {
        exec = "alacritty";
        # exec-arg = ""; # argument
      };
      "org/nemo/preferences" = {
        click-policy = "double";
        date-format = "iso";
        quick-renames-with-pause-in-between = true;
        show-advanced-permissions = true;
        show-full-path-titles = true;
        show-hidden-files = true;
        show-new-folder-icon-toolbar = true;
        show-open-in-terminal-toolbar = true;
        show-reload-icon-toolbar = true;
        show-toggle-extra-pane-toolbar = true;
        size-prefixes = "base-10";
        tooltips-in-icon-view = true;
        tooltips-in-list-view = true;
        click-double-parent-folder = true;
      };
      "org/nemo/preferences/menu-config" = {
        selection-menu-open-as-root = true;
        selection-menu-open-in-new-tab = true;
        selection-menu-pin = true;
      };

    };
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications =
      let
        browser = "brave-origin.desktop";
        documentViewer = "org.pwmt.zathura.desktop";
        imageViewer = "org.gnome.eog.desktop";
        emailClient = "thunderbird.desktop";
        mediaPlayer = "vlc.desktop";
        # fileManager = "org.gnome.nemo.desktop";
        # Real desktop ID shipped by zed-editor: dev.zed.Zed.desktop
        # ("zed.desktop" does not exist in any XDG data dir, so text/plain
        # resolved to nothing and files opened with no handler.)
        textEditor = "dev.zed.Zed.desktop";
      in
      {
        "text/html" = browser;
        "x-scheme-handler/http" = browser;
        "x-scheme-handler/https" = browser;
        "x-scheme-handler/about" = browser;
        "x-scheme-handler/unknown" = browser;

        "application/pdf" = documentViewer;

        "x-scheme-handler/mailto" = emailClient;
        "message/rfc822" = emailClient;
        "text/calendar" = emailClient;
        "text/x-vcard" = emailClient;

        "image/apng" = imageViewer;
        "image/avif" = imageViewer;
        "image/gif" = imageViewer;
        "image/jpeg" = imageViewer;
        "image/png" = imageViewer;
        "image/webp" = imageViewer;
        "image/svg+xml" = imageViewer;
        "video/matroska" = mediaPlayer;
        "video/x-matroska" = mediaPlayer;

        "text/plain" = textEditor;
        "application/octet-stream" = textEditor;
        "x-scheme-handler/zed" = textEditor;

        "inode/directory" = [ "nemo.desktop" ];
        "application/x-gnome-saved-search" = [ "nemo.desktop" ];

      };
  };
  xdg.configFile."mimeapps.list".force = true;
}
