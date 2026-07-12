# Generated via dconf2nix: https://github.com/gvolpe/dconf2nix
{ lib, ... }:

with lib.hm.gvariant;

{
  dconf.settings = {
    "com/github/amezin/ddterm" = {
      background-opacity = 0.5;
      bold-is-bright = false;
      hide-animation-duration = 0.15;
      hide-when-focus-lost = true;
      hide-window-on-esc = false;
      panel-icon-type = "none";
      pointer-autohide = false;
      scrollback-lines = 20000;
      show-animation = "linear";
      show-animation-duration = 0.15;
      tab-label-ellipsize-mode = "start";
      tab-label-width = 7.0e-2;
      window-maximize = false;
      window-size = 1.0;
    };

    "org/gnome/desktop/app-folders" = {
      folder-children = [
        "System"
        "Utilities"
        "YaST"
        "Pardus"
      ];
    };

    "org/gnome/desktop/app-folders/folders/556ad1f7-2bab-4919-aa2f-54a82c359f17" = {
      apps = [
        "startcenter.desktop"
        "base.desktop"
        "calc.desktop"
        "draw.desktop"
        "impress.desktop"
        "math.desktop"
        "writer.desktop"
      ];
      name = "Oficina.directory";
    };

    "org/gnome/desktop/app-folders/folders/7cf4cb63-e7c4-45d6-99b8-1a62abb94d07" = {
      apps = [
        "org.gnome.Boxes.desktop"
        "virtualbox.desktop"
        "com.ranfdev.DistroShelf.desktop"
      ];
      name = "Virtual Thing.directorys";
    };

    "org/gnome/desktop/app-folders/folders/Pardus" = {
      categories = [ "X-Pardus-Apps" ];
      name = "X-Pardus-Apps.directory";
      #translate = true;
    };

    "org/gnome/desktop/app-folders/folders/System" = {
      apps = [
        "org.gnome.baobab.desktop"
        "org.gnome.DiskUtility.desktop"
        "org.gnome.Logs.desktop"
        "org.gnome.Sysprof.desktop"
        "org.gnome.SystemMonitor.desktop"
        "org.gnome.tweaks.desktop"
      ];
      name = "X-GNOME-Shell-System.directory";
      #translate = true;
    };

    "org/gnome/desktop/app-folders/folders/Utilities" = {
      apps = [
        "org.gnome.Decibels.desktop"
        "org.gnome.Connections.desktop"
        "org.gnome.Papers.desktop"
        "org.gnome.font-viewer.desktop"
        "org.gnome.Loupe.desktop"
      ];
      name = "X-GNOME-Shell-Utilities.directory";
      #translate = true;
    };

    "org/gnome/desktop/app-folders/folders/YaST" = {
      categories = [ "X-SuSE-YaST" ];
      name = "suse-yast.directory";
      translate = true;
    };

    "org/gnome/desktop/background" = {
      color-shading-type = "solid";
      picture-options = "zoom";
      #picture-uri = lib.mkForce "file:///nix/store/jadjpc2j9x54kqasr1iwz6ci5bmvr71a-dimmed-background.png";
      #picture-uri-dark = lib.mkForce "file:///nix/store/jadjpc2j9x54kqasr1iwz6ci5bmvr71a-dimmed-background.png";
    };

    "org/gnome/desktop/input-sources" = {
      mru-sources = [
        (mkTuple [
          "xkb"
          "us"
        ])
        (mkTuple [
          "xkb"
          "ru"
        ])
        (mkTuple [
          "xkb"
          "es"
        ])
      ];
      sources = [
        (mkTuple [
          "xkb"
          "us"
        ])
        (mkTuple [
          "xkb"
          "ru"
        ])
        (mkTuple [
          "xkb"
          "es"
        ])
      ];
      /*
        xkb-options = [
             "ctrl:nocaps"
           ];
      */
    };

    "org/gnome/desktop/interface" = {
      accent-color = "teal";
      color-scheme = "prefer-dark";
      cursor-size = 24;
      cursor-theme = "Posy_Cursor";
      enable-animations = true;
      font-antialiasing = "grayscale";
      font-hinting = "medium";
      font-rendering = "automatic";
      font-rgba-order = "vbgr";
      gtk-theme = "adw-gtk3";
      icon-theme = "rose-pine-dawn";
      text-scaling-factor = 1.0;
    };

    "org/gnome/desktop/notifications" = {
      application-children = [
        "librewolf"
        "gnome-about-panel"
        "element-desktop"
        "org-keepassxc-keepassxc"
        "org-gnome-extensions"
      ];
    };

    "org/gnome/desktop/notifications/application/codium" = {
      application-id = "codium.desktop";
    };

    "org/gnome/desktop/notifications/application/element-desktop" = {
      application-id = "element-desktop.desktop";
    };

    "org/gnome/desktop/notifications/application/gnome-about-panel" = {
      application-id = "gnome-about-panel.desktop";
    };

    "org/gnome/desktop/notifications/application/librewolf" = {
      application-id = "librewolf.desktop";
    };

    "org/gnome/desktop/notifications/application/org-gnome-extensions" = {
      application-id = "org.gnome.Extensions.desktop";
    };

    "org/gnome/desktop/notifications/application/org-keepassxc-keepassxc" = {
      application-id = "org.keepassxc.KeePassXC.desktop";
    };

    "org/gnome/desktop/wm/keybindings" = {
      maximize = [ ];
      move-to-monitor-down = [ ];
      move-to-monitor-left = [ ];
      move-to-monitor-right = [ ];
      move-to-monitor-up = [ ];
      move-to-workspace-down = [ ];
      move-to-workspace-left = [ ];
      move-to-workspace-right = [ ];
      move-to-workspace-up = [ ];
      switch-applications = [ ];
      switch-applications-backward = [ ];
      switch-group = [ ];
      switch-group-backward = [ ];
      switch-panels = [ ];
      switch-panels-backward = [ ];
      switch-to-workspace-1 = [ ];
      switch-to-workspace-last = [ ];
      switch-to-workspace-left = [ ];
      switch-to-workspace-right = [ ];
      unmaximize = [ ];
    };

    "org/gnome/desktop/wm/preferences" = {
      workspace-names = [
        "Workspace 1"
        "Workspace 2"
        "Workspace 3"
        "Workspace 4"
      ];
    };
    /*
      "org/gnome/desktop/wm/preferences" = {
        focus-mode = "sloppy";
      };
    */

    "org/gnome/eog/view" = {
      background-color = "#241b26";
    };

    "org/gnome/mutter" = {
      attach-modal-dialogs = true;
      auto-maximize = true;
      edge-tiling = false;
      experimental-features = [ "variable-refresh-rate" ];
      workspaces-only-on-primary = false;
    };

    "org/gnome/mutter/keybindings" = {
      cancel-input-capture = [ ];
      toggle-tiled-left = [ ];
      toggle-tiled-right = [ ];
    };

    "org/gnome/mutter/wayland/keybindings" = {
      restore-shortcuts = [ ];
    };

    "org/gnome/nautilus/preferences" = {
      migrated-gtk-settings = true;
    };

    "org/gnome/settings-daemon/plugins/housekeeping" = {
      donation-reminder-last-shown = mkInt64 1766926461863495;
    };

    "org/gnome/settings-daemon/plugins/media-keys" = {
      custom-keybindings = [
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/"
        "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1/"
      ];
      rotate-video-lock-static = [ ];
      www = [ "<Shift><Control>s" ];
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0" = {
      binding = [ "<Shift><Control>u" ];
      command = "ulauncher";
      name = "ulauncher";
    };

    "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1" = {
      binding = [ "<Shift><super>t" ];
      command = "ghostty";
      name = "ghostty";
    };

    "org/gnome/shell" = {
      disable-user-extensions = false;
      disabled-extensions = [
      ];
      enabled-extensions = [
        "caffeine@patapon.info"
        "drive-menu@gnome-shell-extensions.gcampax.github.com"
        #"blur-my-shell@aunetx"
        "screenshot-window-sizer@gnome-shell-extensions.gcampax.github.com"
        #"tailscale@joaophi.github.com"
        "gsconnect@andyholmes.github.io"
        "Vitals@CoreCoding.com"
        "ddterm@amezin.github.com"
        "paperwm@paperwm.github.com"
        "pingbot@gudlenieks.lv"
        "lilypad@shendrew.github.io"
        #"copyous@boerdereinar.dev"
        "appindicatorsupport@rgcjonas.gmail.com"
      ];
      favorite-apps = [
        "com.mitchellh.ghostty.desktop"
        "org.gnome.Nautilus.desktop"
        "librewolf.desktop"
        "chromium-browser.desktop"
        "codium.desktop"
        "element-desktop.desktop"
        "signal.desktop"
        "obsidian.desktop"
        "org.keepassxc.KeePassXC.desktop"
      ];
      welcome-dialog-last-shown-version = "49.2";
    };

    "org/gnome/shell/extensions/blur-my-shell/appfolder" = {
      brightness = 0.5;
      sigma = 30;
      style-dialogs = 2;
    };

    "org/gnome/shell/extensions/blur-my-shell/applications" = {
      blacklist = [
        "Plank"
        "com.desktop.ding"
        "Conky"
        "com.github.amezin.ddterm"
        "Picture-in-Picture"
      ];
      blur = true;
      blur-on-overview = true;
      brightness = 1.0;
      dynamic-opacity = true;
      enable-all = true;
      opacity = 225;
      sigma = 0;
    };

    "org/gnome/shell/extensions/blur-my-shell/coverflow-alt-tab" = {
      blur = true;
      pipeline = "pipeline_default_rounded";
    };

    "org/gnome/shell/extensions/blur-my-shell/dash-to-dock" = {
      blur = true;
      brightness = 0.6;
      pipeline = "pipeline_default_rounded";
      sigma = 30;
      static-blur = true;
      style-dash-to-dock = 0;
      unblur-in-overview = false;
    };

    "org/gnome/shell/extensions/blur-my-shell/lockscreen" = {
      pipeline = "pipeline_default";
    };

    "org/gnome/shell/extensions/blur-my-shell/overview" = {
      pipeline = "pipeline_defialt_rounded";
    };

    "org/gnome/shell/extensions/blur-my-shell/panel" = {
      brightness = 0.9;
      force-light-text = false;
      pipeline = "pipeline_default";
      sigma = 5;
      static-blur = false;
    };

    "org/gnome/shell/extensions/blur-my-shell/screenshot" = {
      pipeline = "pipeline_default";
    };

    "org/gnome/shell/extensions/blur-my-shell/window-list" = {
      blur = true;
      brightness = 0.6;
      sigma = 30;
    };

    "org/gnome/shell/extensions/caffeine" = {
      cli-toggle = true;
      indicator-position-max = 3;
      user-enabled = true;
    };

    # "org/gnome/shell/extensions/copyous" = {
    #   auto-hide-search = false;
    #   clipboard-orientation = "horizontal";
    #   clipboard-position-horizontal = "fill";
    #   clipboard-position-vertical = "top";
    #   clipboard-size = 500;
    #   disable-hljs-dialog = false;
    #   dynamic-item-height = false;
    #   header-controls-visibility = "visible";
    #   item-height = 170;
    #   item-width = 250;
    #   show-at-pointer = false;
    #   show-header = true;
    #   show-indicator = false;
    #   sync-primary = true;
    #   wiggle-indicator = false;
    # };

    # "org/gnome/shell/extensions/copyous/file-item" = {
    #   file-preview-visibility = "file-preview-or-file-info";
    # };

    # "org/gnome/shell/extensions/copyous/link-item" = {
    #   link-preview-orientation = "vertical";
    # };

    # "org/gnome/shell/extensions/copyous/theme" = {
    #   theme = "system";
    # };

    "org/gnome/shell/extensions/gsconnect" = {
      devices = [ ];
      missing-openssl = false;
      name = "stellar";
    };

    "org/gnome/shell/extensions/gsconnect/device/eda51b18c06e41cfb33235c064da4bd3" = {
      paired = true;
    };

    "org/gnome/shell/extensions/lilypad" = {
      auto-collapse = true;
      hide-indicator = 0;
      ignored-order = [ ];
      lilypad-order = [
        "sni"
        "appindicator_org_freedesktop_StatusNotifierItem"
        #"todoit"
        #"keyboard"
        #"StatusNotifierItem"
        #"copyous"
      ];
      reorder = false;
      rightbox-order = [
        "lilypad"
        "pingbot"
        "keyboard"
      ];
      show-icons = false;
    };

    "org/gnome/shell/extensions/paperwm" = {
      animation-time = 0.15;
      disable-topbar-styling = false;
      drag-drift-speed = 3;
      drift-speed = 3;
      edge-preview-scale = 5.0e-2;
      edge-preview-timeout-continual = true;
      edge-preview-timeout-enable = true;
      gesture-horizontal-fingers = 3;
      gesture-workspace-fingers = 4;
      horizontal-margin = 5;
      last-used-display-server = "Wayland";
      maximize-width-percent = 1.0;
      maximize-within-tiling = true;
      minimap-scale = 0.15;
      minimap-shade-opacity = 100;
      overview-ensure-viewport-animation = 2;
      overview-max-window-scale = 0.30;
      overview-min-windows-per-row = 15;
      restore-attach-modal-dialogs = "true";
      restore-edge-tiling = "true";
      restore-keybinds = ''
        {}
      '';
      restore-workspaces-only-on-primary = "true";
      selection-border-radius-bottom = 15;
      selection-border-radius-top = 15;
      selection-border-size = 3;
      show-focus-mode-icon = true;
      show-open-position-icon = true;
      show-workspace-indicator = false;
      vertical-margin = 5;
      vertical-margin-bottom = 5;
      window-gap = 5;
      window-switcher-preview-scale = 0.15;
    };

    "org/gnome/shell/extensions/paperwm/workspaces" = {
      list = [
        "8ee7a3f5-9c8f-41c6-9fbb-9460e90b3d5e"
        "fb33d93a-7612-4232-a046-746b35b41117"
        "2d7ba989-0bd9-4803-8622-443bed51ef7d"
        "789674cc-6a27-4fad-9e11-db39432da315"
      ];
    };

    "org/gnome/shell/extensions/paperwm/workspaces/2d7ba989-0bd9-4803-8622-443bed51ef7d" = {
      index = 2;
    };

    "org/gnome/shell/extensions/paperwm/workspaces/789674cc-6a27-4fad-9e11-db39432da315" = {
      index = 3;
    };

    "org/gnome/shell/extensions/paperwm/workspaces/8ee7a3f5-9c8f-41c6-9fbb-9460e90b3d5e" = {
      index = 0;
    };

    "org/gnome/shell/extensions/paperwm/workspaces/fb33d93a-7612-4232-a046-746b35b41117" = {
      index = 1;
    };

    "org/gnome/shell/extensions/pingbot" = {
      ping-urls = [
        "https://pak.academy"
        "https://passwords.pak.academy"
        "https://dash.pak.academy"
        "https://git.pak.academy"
        "https://expat.food"
        "https://dev.expat.food"
      ];
      url-statuses = ''
        {"https://passwords.pak.academy":"green","https://pak.academy":"green","https://dash.pak.academy":"green","https://dev.expat.food":"green","https://expat.food":"red","https://git.pak.academy":"green"}
      '';
    };

    "org/gnome/shell/extensions/vitals" = {
      fixed-widths = true;
      hide-icons = false;
      hide-zeros = false;
      hot-sensors = [
        "_memory_usage_"
        "_processor_usage_"
        "__network-rx_max__"
        "__network-tx_max__"
        "_network_public_ip_"
        "_storage_free_"
      ];
      icon-style = 1;
      include-static-info = false;
      menu-centered = false;
      position-in-panel = 0;
      use-higher-precision = false;
    };

    "org/gnome/shell/keybindings" = {
      focus-active-notification = [ ];
      shift-overview-down = [ ];
      shift-overview-up = [ ];
      toggle-message-tray = [ ];
    };

    "org/gnome/shell/world-clocks" = {
      locations = [ ];
    };

    "org/gnome/tweaks" = {
      show-extensions-notice = false;
    };

    /*
      "org/gtk/gtk4/settings/color-chooser" = {
        custom-colors = [
          (mkTuple [
            0.16846665740013123
            0.44333332777023315
            0.432338684797287
            0.4333333373069763
          ])
          (mkTuple [
            0.13226667046546936
            0.3100000023841858
            0.30289068818092346
            0.4333333373069763
          ])
          (mkTuple [
            0.20461107790470123
            0.4833333194255829
            0.4721844494342804
            0.4333333373069763
          ])
          (mkTuple [
            0.20461110770702362
            0.4833333194255829
            0.4721844494342804
            0.4333333373069763
          ])
          (mkTuple [
            0.12491113692522049
            0.4866666793823242
            0.47219645977020264
            0.4333333373069763
          ])
          (mkTuple [
            0.1249111145734787
            0.4866666793823242
            0.47219645977020264
            0.4333333373069763
          ])
          (mkTuple [
            9.706667065620422e-2
            0.3199999928474426
            0.288789302110672
            0.4333333373069763
          ])
          (mkTuple [
            5.2500005811452866e-2
            0.15000000596046448
            0.13634999096393585
            0.20000000298023224
          ])
        ];
        selected-color = mkTuple [
          true
          0.16846665740013123
          0.44333332777023315
          0.432338684797287
          0.4333333373069763
        ];
      };
    */

    "org/gtk/gtk4/settings/debug" = {
      inspector-warning = false;
    };

    "org/gtk/settings/file-chooser" = {
      date-format = "regular";
      location-mode = "path-bar";
      show-hidden = false;
      show-size-column = true;
      show-type-column = true;
      sidebar-width = 244;
      sort-column = "name";
      sort-directories-first = false;
      sort-order = "ascending";
      type-format = "category";
      window-position = mkTuple [
        24
        21
      ];
      window-size = mkTuple [
        1338
        982
      ];
    };

  };
}
# ['caffeine@patapon.info', 'drive-menu@gnome-shell-extensions.gcampax.github.com', 'screenshot-window-sizer@gnome-shell-extensions.gcampax.github.com', 'gsconnect@andyholmes.github.io', 'Vitals@CoreCoding.com', 'ddterm@amezin.github.com', 'paperwm@paperwm.github.com', 'pingbot@gudlenieks.lv', 'lilypad@shendrew.github.io', 'copyous@boerdereinar.dev', 'gsconnect@andyholmes.github.io', 'custom-command-toggle@storageb.github.com', 'extgrid@neuromorph', 'applications-overview-tooltip@RaphaelRochet', 'smart-auto-move@khimaros.com', 'window-fade-in@suhy17.gmail.com', 'wandering-pixel@justinrdonnelly.github.com', 'vscode-search-provider@mrmarble.github.com', 'uptimerobot-monitor@khigashi', 'uptime-kuma-indicator@uptime.dumke.me', 'tofumenu@tofu', 'smartlock@huy.im', 'pressure-visualizer@mecheye.net', 'command-menu@arunk140.com', 'server-communicator@kappa63.github.com', 'command-menu2@goldentree1.github.com']
