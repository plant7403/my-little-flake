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

    bitwarden-desktop

    gnome-boxes
    gnome-decoder
    thunderbird

    #libresprite
    #pixelorama

    dbeaver-bin
    #signal-desktop

    #sptlrx # add ff extention
    #bustle
    #sushi
  ];
  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
