{ pkgs, ... }:
{
  home.packages = with pkgs; [
    mcp-nixos
    cloudflare-warp

    nixfmt
    nil
    nixd
    thunderbird-cli
    # keyguard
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
    vscode-extensions.vadimcn.vscode-lldb

    # zathura # pdf

    aoe
    deskmat
    workmux

    # --- beads ecosystem ---
    beadstui # bt - TUI for beads issue tracker (custom derivation)
    beads-dashboard # visual dashboard for beads (custom derivation)
    bun # bun runtime for opencode-benchmark-dashboard

  ];
  programs.readline.enable = true;

  programs.bash = {
    shellAliases = {
      ocs = "opencode -c";
      ocss = "opencode session list";
    };
    initExtra = ''
      _ocs_complete() {
        COMPREPLY=()
        local word="''${COMP_WORDS[COMP_CWORD]}"
        local sessions
        sessions="$(opencode session list 2>/dev/null | awk '{print $1}')"
        COMPREPLY=($(compgen -W "$sessions" -- "$word"))
      }
      complete -F _ocs_complete ocs
    '';
  };

  # --- benchmark dashboard setup script ---
  home.file.".local/share/scripts/setup-opencode-benchmark-dashboard.sh" = {
    source = ./setup-opencode-benchmark-dashboard.sh;
    executable = true;
    force = true;
  };

  xdg.configFile."workmux/config.yaml".text = ''
    merge_strategy: rebase
    agent: opencode
    panes:
      - command: opencode
        focus: true
  '';

  home.persistence."/persist" = {
    directories = [
      ".config/deskmat"
      ".local/share/Grayjay/"
    ];
    files = [
    ];
  };
}
