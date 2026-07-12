{ pkgs, ... }:
{
  home.packages = with pkgs; [

    nixfmt
    nil
    nixd

    gonzo
    dnsutils
    sirikali
    python313FreeThreading
    transmission_4-gtk
    python313Packages.pip

    deploy-rs

    usbguard-notifier

    nmap
    amberol
    vlc

    prismlauncher
    jdk25_headless
    #alfis

    nym

    grayjay

    boxbuddy
    crun
    distroshelf

    toml2nix
    textsnatcher
    normcap

    doctl
    keep-sorted
    prek # or -> pre-commit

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

    zathura # pdf

  ];
  home.persistence."/persist" = {
    directories = [
      ".local/share/Grayjay/"
    ];
    files = [
    ];
  };
}
