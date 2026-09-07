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

    # aoe
    deskmat
    workmux

    # --- beads ecosystem ---
    beadstui # bt - TUI for beads issue tracker (custom derivation)
    beads-dashboard # visual dashboard for beads (custom derivation)
    bun # bun runtime for opencode-benchmark-dashboard

    # Connect Claude Code to the already-running oplire-daemon proxy on :8080
    # (avoids `oplire connect claude-code` which would spawn a conflicting second proxy)
    (writeShellScriptBin "claude-zen" ''
      set -euo pipefail
      # Proxy endpoint must match modules.oplire.daemon.listen (default 127.0.0.1:8080).
      PROXY="http://127.0.0.1:8080"
      if ! "${pkgs.curl}/bin/curl" -sf --max-time 5 "$PROXY/v1/models" >/dev/null; then
        echo "ERROR: oplire proxy not reachable at $PROXY/v1/models" >&2
        echo "Check: systemctl status oplire-daemon / systemctl --user status opencode-web" >&2
        exit 1
      fi
      if ! command -v claude >/dev/null; then
        echo "ERROR: 'claude' not on PATH (user-installed, not flake-managed)" >&2
        exit 1
      fi
      export ANTHROPIC_BASE_URL="$PROXY"
      # API key from sops (/run/secrets/oplire-api-key, group keys readable); explicit env wins.
      export ANTHROPIC_API_KEY="''${ANTHROPIC_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      # Zen free-model ids are unknown to Claude Code 2.1.x (it would assume a 200k window);
      # restore API-driven behavior. Default model is the first entry of /v1/models.
      export CLAUDE_CODE_DISABLE_UNKNOWN_MODEL_WINDOW_ENFORCEMENT=1
      if [ -z "''${CLAUDE_ZEN_MODEL:-}" ]; then
        # Dynamic default: first id of GET $PROXY/v1/models, parsed with
        # coreutils only (stable {"data":[{"id":...}]} shape, no jq/python).
        # Guarded with || true so set -euo pipefail never trips; empty
        # result falls back to the static big-pickle favorite.
        CLAUDE_ZEN_MODEL="$("${pkgs.curl}/bin/curl" -s --max-time 5 "$PROXY/v1/models" 2>/dev/null | grep -o '"id"[ ]*:[ ]*"[^"]*"' | head -n 1 | cut -d'"' -f4 || true)"
        CLAUDE_ZEN_MODEL="''${CLAUDE_ZEN_MODEL:-big-pickle}"
      fi
      export CLAUDE_ZEN_MODEL
      exec claude --model "$CLAUDE_ZEN_MODEL" "$@"
    '')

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
      ".local/share/Grayjay/"
    ];
    files = [
    ];
  };
}
