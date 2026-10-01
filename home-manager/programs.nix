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

    # 4sl: krita REMOVED from declarative closure (2.7G) — stellar.nix
    # already documents the imperative route:
    #   nix profile install nixpkgs#krita  (or flatpak install org.kde.krita)
    # Persist check: removal deletes no user data (~/.config/krita* stays);
    # no persist entry exists, same as before (state already ephemeral).
    #krita
    gst
    # deploy-rs

    # birdtray
    zellij

    usbguard-notifier

    # 4sl: nmap REMOVED from declarative closure (stateless pentest tool,
    # same precedent as pentesting.nix which is fully commented out).
    # Imperative route: nix profile install nixpkgs#nmap
    #nmap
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
    nix-search-tv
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

    # GATED 2026-09-22 (temporary, owner-ordered): aoe (agent-of-empires,
    # crane-built, slow) off to slim the closure while landing the backlog
    # rebuild. Re-enable: uncomment below + the watcher service at EOF.
    # aoe
    deskmat
    # battery-profiles todo 8: manual tier switching CLI (tlp bat|ac only)
    power-tier-switch
    workmux

    # --- beads ecosystem ---
    beadstui # bt - TUI for beads issue tracker (custom derivation)
    beads-dashboard # visual dashboard for beads (custom derivation)
    bun # bun runtime for opencode-benchmark-dashboard
    sops-mcp # MCP server for SOPS/age secrets (custom derivation, stdio)

    # Headless `opencode run` that never dies on a direct-Console limit error
    # (bd my-little-flake-48ta: tasks stalled while the proxy pool sat healthy).
    # First attempt runs the caller args as-is (direct pool default). If it
    # exits non-zero AND combined output matches a limit signature, exit with
    # the failure status (rotator retry owned by bejn). Callers that already
    # pass -m/--model get a single attempt (no model-arg surgery). Limit
    # signatures mirror the quota-watch scan (bare "429" excluded: token counts
    # false-positive).
    (writeShellScriptBin "opencode-failover-run" ''
      set -uo pipefail
      if ! command -v opencode >/dev/null 2>&1; then
        echo "ERROR: 'opencode' not on PATH (programs.opencode not active)" >&2
        exit 127
      fi
      LIMIT_RE='Rate limit exceeded|Free usage exceeded|free tier can only be used from within OpenCode|free tier|usage exceeded|Too Many Requests'
      has_model=0
      for a in "$@"; do
        case "$a" in -m|--model|--model=*) has_model=1 ;; esac
      done
      out="$(mktemp)"
      trap 'rm -f "$out"' EXIT
      opencode run "$@" 2>&1 | tee "$out"
      code="''${PIPESTATUS[0]}"
      if [ "$code" -ne "0" ] && [ "$has_model" = "0" ] && grep -a -E -q "$LIMIT_RE" "$out"; then
        # oplire archived 2026-09-23; rotator retry owned by bejn
        :
      fi
      exit "$code"
    '')

    # Hermes Agent via the dual-VM rotator proxy, VM B primary on :18024 (stopgap 2026-09-23)
    # (host ssh -L 18024 -p 2224; A :18023 dead).
    # Model selection is config-driven via home-manager/hermes.nix provider
    # `rotator-vm` (`default_model: mimo-v2.5-free`); --provider selects it since
    # hermes supports the --provider flag (verified via --help).
    # Launches the classic REPL (`--cli`), matching hermes-zen.
    (writeShellScriptBin "hermes-zen-vm" ''
      set -euo pipefail
      # Proxy endpoint is the VM B tunnel (ssh -L 18024:127.0.0.1:8000 -p 2224).
      PROXY="http://127.0.0.1:18024"
      # Health gate: POST the tiny PONG probe through the message path.
      # GET /v1/models is NOT a health signal — the proxy answers 200 with a
      # static fallback on any upstream error (u0sl) — so only a real
      # /v1/messages round-trip proves the pool is usable.
      if ! "${pkgs.curl}/bin/curl" -sf --max-time 60 -X POST "$PROXY/v1/messages" \
        -H 'Content-Type: application/json' \
        -d '{"model":"mimo-v2.5-free","max_tokens":8,"messages":[{"role":"user","content":"PONG"}]}' >/dev/null; then
        echo "ERROR: vm-rotator proxy message path unhealthy at $PROXY/v1/messages" >&2
        echo "Check: VM B tunnel (ssh -L 18024:127.0.0.1:8000 -p 2224) is up" >&2
        exit 1
      fi
      if ! command -v hermes >/dev/null; then
        echo "ERROR: 'hermes' not on PATH (flake-managed via pkgs/hermes-agent.nix)" >&2
        exit 1
      fi
      export ANTHROPIC_BASE_URL="$PROXY"
      # Provider auth for the rotator-vm entry (home-manager/hermes.nix
      # `key_env: ROTATOR_API_KEY`); explicit env wins, dummy fallback keeps
      # the wrapper runnable without a real key, archived sops key file last resort.
      export ROTATOR_API_KEY="''${ROTATOR_API_KEY:-dummy}"
      if [ "$ROTATOR_API_KEY" = "dummy" ] && [ -r /run/secrets/oplire-api-key ]; then
        ROTATOR_API_KEY="$(cat /run/secrets/oplire-api-key)"
        export ROTATOR_API_KEY
      fi
      # Compat export for any env-reading code paths.
      export OPLIRE_API_KEY="''${OPLIRE_API_KEY:-$ROTATOR_API_KEY}"
      exec hermes --cli --provider rotator-vm "$@"
    '')

  ];
  # claude-zen model allowlist: exactly the 6 working free-model ids,
  # verbatim and in proxy order (big-pickle first so Default resolves to it).
  # nemotron-3.5-lightning-free excluded: 500s via proxy (r6g, mirrors
  # home-manager/opencode.nix). Consumed
  # via `claude --settings` in the wrapper above; full IDs with no built-in
  # picker row appear as their own labeled /model rows (Claude Code >= 2.1.199).
  xdg.configFile."claude-zen/allowlist.json".text = builtins.toJSON {
    availableModels = [
      "big-pickle"
      "ling-3.0-flash-fin-free"
      "mimo-v2.5-free"
      "muse-spark-1.2-contributor-free"
      "muse-spark-1.3-contributor-free"
      "nemotron-3-ultra-free"
    ];
    enforceAvailableModels = true;
  };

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
  # GATED 2026-09-22 with the aoe package above (no binary -> watcher loop
  # would just error every 15s). Re-enable together.
  # systemd.user.services.aoe-focus-watcher = {
  #   Unit = {
  #     Description = "AoE auto-focus watcher (urgent/error sessions)";
  #   };
  #   Service = {
  #     Type = "simple";
  #     ExecStart = "${aoe-focus-watcher}/bin/aoe-focus-watcher";
  #     Restart = "on-failure";
  #     RestartSec = 15;
  #   };
  #   Install = {
  #     WantedBy = [ "default.target" ];
  #   };
  # };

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
