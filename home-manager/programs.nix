{ pkgs, ... }:
let
  aoe-focus-watcher = pkgs.writeShellScriptBin "aoe-focus-watcher" ''
    PATH="${pkgs.jq}/bin:${pkgs.coreutils}/bin:$PATH"
    while true; do
      status_json=$(aoe status --json 2>/dev/null)
      waiting=$(echo "$status_json" | jq -r '.waiting // 0')
      if [ "$waiting" -gt 0 ]; then
        urgent_id=$(echo "$status_json" | jq -r '
          .sessions[]? | select((.status == "Waiting" or .status == "Error")
                   and ((.color == "red") or (.urgent == true) or (.status == "Error")))
          | .id
        ' 2>/dev/null | head -n 1)
        if [ -n "$urgent_id" ]; then
          aoe session color "$urgent_id" red 2>/dev/null || true
          if command -v tmux >/dev/null 2>&1; then
            tmux has-session -t "$urgent_id" 2>/dev/null \
              && tmux switch-client -t "$urgent_id" 2>/dev/null \
              || aoe session attach "$urgent_id" 2>/dev/null \
              || true
          fi
        fi
      fi
      sleep 15
    done
  '';
in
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
    sops-mcp # MCP server for SOPS/age secrets (custom derivation, stdio)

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
      export ANTHROPIC_API_KEY="''${ANTHROPIC_API_KEY:-oplire-proxy-key}"
      # Zen free-model ids are unknown to Claude Code 2.1.x (it would assume a 200k window);
      # restore API-driven behavior. Default model is the first entry of /v1/models.
      export CLAUDE_CODE_DISABLE_UNKNOWN_MODEL_WINDOW_ENFORCEMENT=1
      exec claude --model "''${CLAUDE_ZEN_MODEL:-glm-4.7-free}" "$@"
    '')

  ];
  programs.readline.enable = true;

  programs.bash = {
    shellAliases = {
      ocs = "opencode -c";
      ocss = "opencode session list";
      # AoE workflow aliases
      aoe-new = "aoe add . -c opencode -l";
      aoe-status = "aoe status --json | jq '.sessions[]? | {title, status, color}'";
      aoe-focus = "aoe status --json | jq -r '.sessions[]? | select(.status == \"Waiting\" or .status == \"Error\") | \"\\(.id) \\(.title) \\(.status)\"'";
      aoe-web = "aoe serve";
      aoe-sessions = "aoe list --json | jq '.[] | {id, title, status, worktree}'";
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

      # AoE focus watcher: auto-attach urgent/error sessions
      aoe-watch() {
        local auto_attach="''${1:-1}"
        while true; do
          local status_json
          status_json=$(aoe status --json 2>/dev/null) || { sleep 15; continue; }
          local waiting
          waiting=$(echo "$status_json" | jq -r '.waiting // 0')
          if [ "$waiting" -gt 0 ]; then
            local urgent_id
            urgent_id=$(echo "$status_json" | jq -r '
              .sessions[]?
              | select((.status == "Waiting" or .status == "Error")
                       and ((.color == "red") or (.urgent == true) or (.status == "Error")))
              | .id
            ' 2>/dev/null | head -n 1)
            if [ -n "$urgent_id" ]; then
              aoe session color "$urgent_id" red 2>/dev/null || true
              if [ "$auto_attach" = "1" ] && command -v tmux >/dev/null 2>&1; then
                tmux has-session -t "$urgent_id" 2>/dev/null && tmux switch-client -t "$urgent_id" 2>/dev/null || aoe session attach "$urgent_id" 2>/dev/null || true
              fi
            fi
          fi
          sleep 15
        done
      }

      # AoE consume: capture victim, ask survivor to absorb
      aoe-consume() {
        local survivor="''${1:?survivor id/title required}"
        local victim="''${2:?victim id/title required}"
        echo "===> capturing victim output"
        aoe session capture "$victim" -n 200 --strip-ansi > /tmp/victim-capture.txt 2>/dev/null
        aoe worktree info "$victim" 2>/dev/null | tee /tmp/victim-worktree.txt
        echo "===> asking survivor to absorb"
        aoe send "$survivor" "Absorb session $victim. Capture at /tmp/victim-capture.txt. Worktree info at /tmp/victim-worktree.txt. List files and propose next steps."
      }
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

  # AoE systemd user services
  systemd.user.services.aoe-focus-watcher = {
    Unit = {
      Description = "AoE auto-focus watcher (urgent/error sessions)";
    };
    Service = {
      Type = "simple";
      ExecStart = "${aoe-focus-watcher}/bin/aoe-focus-watcher";
      Restart = "on-failure";
      RestartSec = 15;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };

  home.persistence."/persist" = {
    directories = [
      ".local/share/Grayjay/"
      # AoE session state (survives reboots)
      ".local/share/aoe"
      ".config/aoe"
    ];
    files = [
    ];
  };
}
