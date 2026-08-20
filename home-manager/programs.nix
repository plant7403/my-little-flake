{ pkgs, ... }:
{
  home.packages = with pkgs; [

    nixfmt
    nil
    nixd

    # gonzo
    dnsutils
    sirikali
    transmission_4-gtk
    #python315FreeThreading
    #python315Packages.pip
    #
    playerctl

    krita
    gst
    deploy-rs

    birdtray
    zellij

    usbguard-notifier

    nmap
    amberol
    vlc

    prismlauncher
    jdk25_headless
    #alfis

    nym

    grayjay

    # boxbuddy
    # crun
    # distroshelf

    toml2nix
    # textsnatcher
    # normcap

    # doctl
    # keep-sorted
    # prek # or -> pre-commit

    bat
    lsd
    delta
    duf
    fd
    ripgrep
    jq
    tldr
    gtop
    gping
    procs
    htop
    smartmontools
    perf

    # zathura # pdf

  ];
  programs.readline.enable = true;

  home.persistence."/persist" = {
    directories = [
      ".local/share/Grayjay/"
    ];
    files = [
    ];
  };
}
