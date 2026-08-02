{ pkgs, inputs, ... }:
{
  imports = [
    ./home.nix

    # inputs.noctalia.homeModules.default
  ];

  home.packages = with pkgs; [
    #ardour
    #guitarix
    #godot_4
    #flatpak
    #blender
    clapper
    #inkscape
    #krita
    #libreoffice
    pkgs.gst_all_1.gst-plugins-base
    pkgs.gst_all_1.gst-plugins-good
    pkgs.gst_all_1.gst-plugins-bad
    pkgs.gst_all_1.gst-plugins-ugly
    pkgs.gst_all_1.gst-plugins-rs
    rnote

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
  # programs.noctalia = {
  #   enable = true;

  #   settings = {
  #     # This may also be a string or path to a .toml file.
  #     #theme = {
  #     #  mode = "dark";
  #     #  source = "builtin";
  #     #  builtin = "Catppuccin";
  #     #};

  #     #wallpaper = {
  #     #  enabled = true;
  #     #  default.path = "/path/to/wallpapers/wallpaper.png";
  #     #};
  #   };
  # };
  programs.alacritty.enable = true; # Super+T in the default setting (terminal)
  programs.fuzzel.enable = true; # Super+D in the default setting (app launcher)
  programs.swaylock.enable = true; # Super+Alt+L in the default setting (screen locker)
  programs.waybar.enable = true; # launch on startup in the default setting (bar)
  services.mako.enable = true; # notification daemon
  services.swayidle.enable = true; # idle management daemon
  services.polkit-gnome.enable = true; # polkit
  services.udiskie = {
    enable = true;
    settings = {
      # workaround for
      # https://github.com/nix-community/home-manager/issues/632
      program_options = {
        # replace with your favorite file manager
        file_manager = "${pkgs.nautilus}/bin/nautilus";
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
