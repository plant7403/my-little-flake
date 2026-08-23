{
  pkgs,
  inputs,
  config,
  lib,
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

    #sptlrx # add ff extention
    #bustle
    #sushi
    swaybg # wallpaper
    xwayland-satellite # xwayland support
  ];

  services.wluma.enable = true;
  services.wluma.systemd.enable = true;
  services.wluma.settings = { };
  # services.wluma.package
  services.wluma.systemd.target = "graphical.target";
  xdg.portal.config.niri = {
    "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ]; # or "kde"
  };
  # nix shell nixpkgs#json-diff -c bash -c "json-diff <(jq -S . ~/.config/noctalia/settings.json) <(noctalia-shell ipc call state all | jq -S .settings)"
  xdg.configFile."niri/config.kdl".source =
    pkgs.runCommand "niri-config-checked" { nativeBuildInputs = [ pkgs.niri ]; }
      ''
        niri validate --config ${./config.kdl}
        cp ${./config.kdl} $out
      '';
  wayland.windowManager.niri.extraConfig = "./animations/glitch-cyberpunk.kdl";

  #wayland.windowManager.niri.extraConfig = ./config.kdl;
  services.kdeconnect.enable = true;
  # services.hyprpolkitagent.enable = true;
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
  programs.alacritty.enable = true; # Super+T in the default setting (terminal)
  programs.alacritty = {

    settings = {
      padding = {
        x = "5";
        y = "5";
      };
      # dynamic-padding = true;
    };
  };
# nixGL.vulkan.enable = true;
  programs.fuzzel.enable = true; # Super+D in the default setting (app launcher)
  programs.swaylock.enable = true; # Super+Alt+L in the default setting (screen locker)
  programs.swaylock.package = pkgs.swaylock-effects; # Super+Alt+L in the default setting (screen locker)
  programs.swaylock.settings = {
    # indicator-idle-visible = true;
    # indicator-radius = 0;
    # line-color = "ffffff";
    # show-failed-attempts = true;
    # font-size = 24;
  };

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
    default-timeout = 3;
    # font = "monospace 10";
    height = 75;
    width = 250;
    icons = true;
    ignore-timeout = false;
    layer = "top";
    margin = 10;
    markup = true;
  };
  # services.swayidle.enable = true; # idle management daemon
  # services.polkit-gnome.enable = true; # polkit
  services.udiskie = {
    enable = true;
    settings = {
      program_options = {
        file_manager = "${pkgs.nemo-with-extensions}/bin/nemo";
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
