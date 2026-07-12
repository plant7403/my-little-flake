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

    #inkscape
    #krita
    #libreoffice
    rnote

    #bitwarden-desktop

    gnome-boxes
    gnome-decoder
    thunderbird

    #libresprite
    #pixelorama

    dbeaver-bin
    signal-desktop
    nemo-with-extensions

    #sptlrx # add ff extention
    #bustle
    #sushi
  ];
  services.udiskie = {
    enable = true;
    settings = {
      # workaround for
      # https://github.com/nix-community/home-manager/issues/632
      program_options = {
        # replace with your favorite file manager
        file_manager = "${pkgs.nemo-with-extensions}/bin/nemo";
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
