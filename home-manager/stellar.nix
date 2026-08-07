{
  pkgs,
  inputs,
  config,
  ...
}:
{
  imports = [
    ./home.nix
    inputs.noctalia.homeModules.default
    ./bt_lock.nix
  ];

  home.packages = with pkgs; [
    #ardour
    #guitarix
    #godot_4
    #flatpak
    #blender
    # clapper
    udiskie
    #inkscape
    krita
    #libreoffice
    # pkgs.gst_all_1.gst-plugins-base
    # pkgs.gst_all_1.gst-plugins-good
    # pkgs.gst_all_1.gst-plugins-bad
    # pkgs.gst_all_1.gst-plugins-ugly
    # pkgs.gst_all_1.gst-plugins-rs
    rnote
    mpvpaper
    #bitwarden-desktop

    #gnome-boxes
    #gnome-decoder
    thunderbird

    #libresprite
    #pixelorama

    dbeaver-bin
    signal-desktop
    #nemo-with-extensions

    #sptlrx # add ff extention
    #bustle
    #sushi
    swaybg # wallpaper
    xwayland-satellite # xwayland support
  ];
  xdg.portal.config.niri = {
    "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ]; # or "kde"
  };

  xdg.configFile."niri/config.kdl".source =
    pkgs.runCommand "niri-config-checked"
      {
        nativeBuildInputs = [ pkgs.niri ];
      }
      ''
        niri validate --config ${./config.kdl}
        cp ${./config.kdl} $out
      '';
  services.kdeconnect.enable = true;
  # programs.sherlock = {
  #   enable = true;

  #   # to run sherlock as a daemon
  #   systemd.enable = true;

  #   # If wanted, you can use this line for the _latest_ package. / Otherwise, you're relying on nixpkgs to update it frequently enough.
  #   # For this to work, make sure to add sherlock as a flake input!
  #   # package = inputs.sherlock.packages.${pkgs.system}.default;

  #   # config.toml
  #   settings = { };

  #   # sherlock_alias.json
  #   aliases = {
  #     vesktop = {
  #       name = "Discord";
  #     };
  #   };

  #   # sherlockignore
  #   ignore = ''
  #     Avahi*
  #   '';

  #   # fallback.json
  #   launchers = [
  #     {
  #       name = "Calculator";
  #       type = "calculation";
  #       args = {
  #         capabilities = [
  #           "calc.math"
  #           "calc.units"
  #         ];
  #       };
  #       priority = 1;
  #     }
  #     {
  #       name = "App Launcher";
  #       type = "app_launcher";
  #       args = { };
  #       priority = 2;
  #       home = "Home";
  #     }
  #   ];

  #   # main.css
  #   style = /* css */ ''
  #     * {
  #       font-family: sans-serif;
  #     }
  #   '';
  # };
  programs.noctalia = {
    enable = true;

    settings = {
      # This may also be a string or path to a .toml file.
      #theme = {
      #  mode = "dark";
      #  source = "builtin";
      #  builtin = "Catppuccin";
      #};

      # wallpaper = {
      #   enabled = true;
      #   default.path = config.stylix.image;
      # };
    };
  };
  # programs.alacritty.enable = true; # Super+T in the default setting (terminal)
  programs.fuzzel.enable = true; # Super+D in the default setting (app launcher)
  programs.swaylock.enable = true; # Super+Alt+L in the default setting (screen locker)
  # programs.swaylock.package = pkgs.swaylock-fancy; # Super+Alt+L in the default setting (screen locker)
  programs.swaylock.settings = {
    # color = "808080";
    font-size = 24;
    indicator-idle-visible = false;
    indicator-radius = 100;
    line-color = "ffffff";
    show-failed-attempts = true;
  };
  # programs.waybar.enable = true; # launch on startup in the default setting (bar)
  # programs.waybar.settings = {
  #   mainBar = {
  #     layer = "top";
  #     position = "top";
  #     height = 30;
  #     output = [
  #       "eDP-1"
  #       "HDMI-A-1"
  #     ];
  #     modules-left = [
  #       "sway/workspaces"
  #       "sway/mode"
  #       "wlr/taskbar"
  #     ];
  #     modules-center = [
  #       "sway/window"
  #       "custom/hello-from-waybar"
  #     ];
  #     modules-right = [
  #       "mpd"
  #       "custom/mymodule#with-css-id"
  #       "temperature"
  #     ];

  #     "sway/workspaces" = {
  #       disable-scroll = true;
  #       all-outputs = true;
  #     };
  #     "custom/hello-from-waybar" = {
  #       format = "hello {}";
  #       max-length = 40;
  #       interval = "once";
  #       exec = pkgs.writeShellScript "hello-from-waybar" ''
  #         echo "from within waybar"
  #       '';
  #     };
  #   };
  # };
  # programs.waybar.style = ''
  #   * {
  #     border: none;
  #     border-radius: 0;
  #     font-family: Source Code Pro;
  #   }
  #   window#waybar {
  #     background: #16191C;
  #     color: #AAB2BF;
  #   }
  #   #workspaces button {
  #     padding: 0 5px;
  #   }
  # '';
  # programs.waybar.systemd.enable = true;
  services.mako.enable = true; # notification daemon
  services.mako.settings = {
    "actionable=true" = {
      anchor = "top-left";
    };
    actions = true;
    anchor = "top-right";
    # background-color = "#000000";
    # border-color = "#FFFFFF";
    # border-radius = 0;
    default-timeout = 1;
    # font = "monospace 10";
    height = 75;
    width = 250;
    icons = true;
    ignore-timeout = false;
    layer = "top";
    margin = 10;
    markup = true;
  };
  services.swayidle.enable = true; # idle management daemon
  services.polkit-gnome.enable = true; # polkit
  services.udiskie = {
    enable = true;
    settings = {
      program_options = {
        file_manager = "${pkgs.nautilus}/bin/nautilus";
        udisks_version = 2;
      };
    };
  };

  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
