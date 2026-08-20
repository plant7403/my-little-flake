{
  pkgs,
  config,
  lib,
  ...
}:
{
  imports = [ ./dconf.nix ];

  home.packages = with pkgs; [
    # #gnomeExtensions.user-themes
    # gnomeExtensions.tray-icons-reloaded
    # gnomeExtensions.vitals
    # gnomeExtensions.grand-theft-focus

    # #gnomeExtensions.blur-my-shell

    # gnomeExtensions.appindicator
    # gnomeExtensions.caffeine
    # gnomeExtensions.tailscale-qs
    # #gnomeExtensions.tailscale-status
    # gnomeExtensions.gsconnect
    # gnomeExtensions.syncthing-indicator
    # #gnomeExtensions.syncthing-toggle

    # #gnomeExtensions.syncthing-indicator

    # #gnomeExtensions.clipqr
    # gnomeExtensions.ddterm

    # gnomeExtensions.paperwm
    # #light
    # #emote
    # #gnome-tweaks

    # #gnomeExtensions.gestureImprovements

    # #ulauncher

    # gnomeExtensions.ping-bot
    # #gnomeExtensions.copyous
    # gnomeExtensions.lilypad
    # #gnomeExtensions.all-in-one-clipboard

    # #gpaste
    # libgda6 # needed for copyous
    # gsound # needed for copyous
    # gnomeExtensions.copyous
    # gnomeExtensions.live-lock-screen
    # #libgdata
    # #libgdamm
    # #gsound
    # #gensio
    # #highlight
    # gnomeExtensions.xwayland-indicator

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
    gst_all_1.gst-plugins-rs
    gst_all_1.gst-libav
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
  # services.polkit-gnome.enable = true;

  /*
    xdg.configFile."gtk-3.0/bookmarks".force = true;
    xdg.configFile."gtk-3.0/bookmarks".text = ''
      file:///home/inti/Documentos Documents
      ...
    '';
  */
  xdg.desktopEntries.nemo = {
    name = "Nemo";
    exec = "${pkgs.nemo-with-extensions}/bin/nemo";
  };
  xdg.mimeApps = {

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
      #"file://${config.services.syncthing.settings.folders."sync".path}"
      #"file://${self}"
    ]; # TODO: NEED FIX; everything in english !!!
  };

  # xdg.autostart = {
  #   enable = true;
  #   entries = [
  #     "${pkgs.element-desktop}/share/applications/element-desktop.desktop" # ${pkgs.element-desktop}/share/applications/
  #     # "${pkgs.element-desktop}/share/applications/element-desktop.desktop" # ${pkgs.element-desktop}/share/applications/
  #   ];
  # };
  programs.sftpman.enable = true;
  dconf = {
    settings = {
      "org/cinnamon/desktop/applications/terminal" = {
        exec = "ghostty";
        # exec-arg = ""; # argument
      };
      "org/nemo/preferences" = {
        click-policy = "double";
        date-format = "iso";
        show-advanced-permissions = true;
        show-hidden-files = true;
        show-toggle-extra-pane-toolbar = true;
        size-prefixes = "base-10";
        tooltips-in-icon-view = false;
        tooltips-in-list-view = false;
      };
      "org/nemo/preferences/menu-config" = {
        selection-menu-open-as-root = false;
        selection-menu-open-in-new-tab = false;
        selection-menu-pin = false;
      };

    };
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications =
      let
        browser = "librewolf.desktop";
        documentViewer = "org.pwmt.zathura.desktop";
        imageViewer = "org.gnome.eog.desktop";
        emailClient = "thunderbird.desktop";
        # fileManager = "org.gnome.nemo.desktop";
        textEditor = "zed.desktop";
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

        # "file" = fileManager;
        # "file" = fileManager;
        # "file" = fileManager;

        "text/plain" = textEditor;
        "application/octet-stream" = textEditor;

        "inode/directory" = [ "nemo.desktop" ];
        "application/x-gnome-saved-search" = [ "nemo.desktop" ];

      };
  };
  xdg.configFile."mimeapps.list".force = true;

  home.persistence."/persist" = {
    # blocksort
    directories = [
      ".config/gsconnect/"
      ".local/share/copyous@boerdereinar.dev"
      ".config/copyous@boerdereinar.dev"
      ".cache/copyous@boerdereinar.dev"
    ];
    files = [
      ".config/syncthingtray.ini"
    ];
  };
}
