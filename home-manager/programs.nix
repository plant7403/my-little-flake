{ pkgs, ... }:
{
  home.packages = with pkgs; [
    mcp-nixos
    nixfmt
    nil
    nixd
    thunderbird-cli
    # gonzo
    dnsutils
    sirikali
    transmission_4-gtk
    deploy-rs
    #python315FreeThreading
    #python315Packages.pip
    #
    playerctl

    krita
    gst
    # deploy-rs

    # birdtray
    zellij

    usbguard-notifier

    nmap
    # amberol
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
    nix-converter
    nurl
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

    aoe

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
