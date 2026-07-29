{ pkgs, ... }:
{
  imports = [
    ./home.nix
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

  ];
  # services.wl-clip-persist.enable = true;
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
