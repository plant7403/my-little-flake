{ pkgs, lib, ... }:
{
  home.packages = with pkgs; [
    mcp-nixos
    dnsutils
    oh-my-logo
    free-coding-models
    (lib.hiPrio oh-my-pi)
    color-banner

    nixfmt
    nil
    nixd
    thunderbird-cli

    playerctl
    gst

    usbguard-notifier
    jdk25_headless

    nym

    grayjay

    transmission_4-gtk
    # opencode-benchmark-dashboard runtime + SOPS/age MCP server
    bun
    sops-mcp

    deskmat
    nix-converter
    sirikali
    nurl
    smartmontools # smartd monitors /dev/nvme0n1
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
    psmisc # fuser, killall, pstree
    htop
  ];
}
