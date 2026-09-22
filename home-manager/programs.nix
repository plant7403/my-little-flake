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

    # Connect Claude Code to the already-running oplire-daemon proxy on :8080
    # (avoids `oplire connect claude-code` which would spawn a conflicting second proxy)
    #
    # SETTINGS MECHANISM (decided 2026-09-08, see
    # .omo/evidence/pi-models/claude-zen-fix.txt): availableModels +
    # enforceAvailableModels are delivered via `claude --settings
    # <allowlist.json>` (additive settings file), NOT by home-managing
    # ~/.claude/settings.json — that file is Claude-owned user state (`/model`
    # writes its `model` key there; upstream docs warn that generated or
    # read-only copies cause "change lost in new sessions"). No
    # managed-settings path exists on this machine (/etc/claude-code/ absent,
    # and creating it needs root), so --settings is the declarative route with
    # zero fight over Claude's writes.
    # Gateway discovery deliberately NOT enabled: the claude|anthropic
    # id-substring filter drops all 7 proxy ids anyway (report §2), so
    # discovery could only re-surface built-ins, never the proxy list.
    (writeShellScriptBin "claude-zen" ''
      set -euo pipefail
      # Proxy endpoint must match modules.oplire.daemon.listen (default 127.0.0.1:8080).
      PROXY="http://127.0.0.1:8080"
      # Canonical 7 free-model chat ids served by GET $PROXY/v1/models (big-pickle first).
      # jev-1.13-free (8th :3000 id) excluded: TypeSafe decision model, no chat (bkuc 2026-09-20).
      ZEN_MODELS="big-pickle ling-3.0-flash-fin-free mimo-v2.5-free muse-spark-1.2-contributor-free muse-spark-1.3-contributor-free nemotron-3-ultra-free nemotron-3.5-lightning-free"
      ZEN_SETTINGS="''${XDG_CONFIG_HOME:-$HOME/.config}/claude-zen/allowlist.json"
      # `claude-zen pick [args...]` -> menu over the 7 ids (fzf when on PATH,
      # else a numbered menu), then continue as a normal launch. Default is
      # big-pickle (option 1 / empty choice).
      if [ "''${1:-}" = "pick" ]; then
        shift
        if command -v fzf >/dev/null 2>&1; then
          pick="$(printf '%s\n' $ZEN_MODELS | fzf --prompt='claude-zen> ' --height=10 --border || true)"
          [ -n "''${pick:-}" ] || exit 0
          CLAUDE_ZEN_MODEL="$pick"
        else
          PS3="claude-zen model (default big-pickle): "
          select pick in $ZEN_MODELS; do
            CLAUDE_ZEN_MODEL="''${pick:-big-pickle}"
            break
          done || true
        fi
        export CLAUDE_ZEN_MODEL
      fi
      # Health gate: POST the tiny PONG probe through the message path.
      # GET /v1/models is NOT a health signal — the proxy answers 200 with a
      # static fallback on any upstream error (u0sl) — so only a real
      # /v1/messages round-trip proves the pool is usable.
      if ! "${pkgs.curl}/bin/curl" -sf --max-time 60 -X POST "$PROXY/v1/messages" \
        -H 'Content-Type: application/json' \
        -d '{"model":"big-pickle","max_tokens":8,"messages":[{"role":"user","content":"PONG"}]}' >/dev/null; then
        echo "ERROR: oplire proxy message path unhealthy at $PROXY/v1/messages" >&2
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
      # Model allowlist hides built-in Claude models (user has no Anthropic
      # account). Warn-but-continue if the file is missing (e.g. wrapper run
      # before home-manager activation installs it).
      if [ -f "$ZEN_SETTINGS" ]; then
        set -- --settings "$ZEN_SETTINGS" "$@"
      else
        echo "WARNING: allowlist $ZEN_SETTINGS missing (activate home-manager); built-ins NOT hidden" >&2
      fi
      exec claude --model "$CLAUDE_ZEN_MODEL" "$@"
    '')
    (writeShellScriptBin "claude-zen-pick" ''
      set -euo pipefail
      exec claude-zen pick "$@"
    '')

    # Headless `opencode run` that never dies on a direct-Console limit error
    # (bd my-little-flake-48ta: tasks stalled while the proxy pool sat healthy).
    # First attempt runs the caller args as-is (direct pool default). If it
    # exits non-zero AND combined output matches a limit signature, retry ONCE
    # on the oplire pool and exit with the retry status. Callers that already
    # pass -m/--model get a single attempt (no model-arg surgery). Limit
    # signatures mirror the oplire-quota-watch TUI scan in
    # modules/nixos/oplire.nix (bare "429" excluded: token counts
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
        echo "opencode-failover-run: direct pool limit hit, retrying once on oplire/big-pickle..." >&2
        opencode run -m oplire/big-pickle "$@"
        code="$?"
      fi
      exit "$code"
    '')

    # Connect Hermes Agent to the already-running oplire-daemon proxy on :8080
    # (same shape as claude-zen above; model selection is config-driven via
    # home-manager/hermes.nix `default_model: big-pickle`, since hermes has
    # no --model CLI flag — selection happens in config + in-session /model).
    # Launches the classic REPL (`--cli`), matching agent-manager's tested
    # default for Hermes.
    (writeShellScriptBin "hermes-zen" ''
      set -euo pipefail
      # Proxy endpoint must match modules.oplire.daemon.listen (default 127.0.0.1:8080).
      PROXY="http://127.0.0.1:8080"
      # Health gate: POST the tiny PONG probe through the message path.
      # GET /v1/models is NOT a health signal — the proxy answers 200 with a
      # static fallback on any upstream error (u0sl) — so only a real
      # /v1/messages round-trip proves the pool is usable.
      if ! "${pkgs.curl}/bin/curl" -sf --max-time 60 -X POST "$PROXY/v1/messages" \
        -H 'Content-Type: application/json' \
        -d '{"model":"big-pickle","max_tokens":8,"messages":[{"role":"user","content":"PONG"}]}' >/dev/null; then
        echo "ERROR: oplire proxy message path unhealthy at $PROXY/v1/messages" >&2
        echo "Check: systemctl status oplire-daemon / systemctl --user status opencode-web" >&2
        exit 1
      fi
      if ! command -v hermes >/dev/null; then
        echo "ERROR: 'hermes' not on PATH (flake-managed via pkgs/hermes-agent.nix)" >&2
        exit 1
      fi
      export ANTHROPIC_BASE_URL="$PROXY"
      # API key from sops (/run/secrets/oplire-api-key, group keys readable); explicit env wins.
      # (Provider auth itself resolves via key_env in ~/.hermes/config.yaml;
      # this export covers any env-reading code paths, mirroring claude-zen.)
      export ANTHROPIC_API_KEY="''${ANTHROPIC_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      # Provider auth for the oplire entry (home-manager/hermes.nix `key_env:
      # OPLIRE_API_KEY`). key_cmd is NOT used: it mints a CommandTokenSource
      # object that crashes the model-switch path (AttributeError on .strip();
      # switch-fix 2026-09-08) — env carries a plain string instead.
      export OPLIRE_API_KEY="''${OPLIRE_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      exec hermes --cli "$@"
    '')

    # Hermes Agent via the vm-rotator proxy on :8000 (same shape as hermes-zen
    # above, but PROXY points at the vm-rotator SSH tunnel, not oplire :8080).
    # Model selection is config-driven via home-manager/hermes.nix provider
    # `rotator-vm` (`default_model: mimo-v2.5-free`); --provider selects it since
    # hermes supports the --provider flag (verified via --help).
    # Launches the classic REPL (`--cli`), matching hermes-zen.
    (writeShellScriptBin "hermes-zen-vm" ''
      set -euo pipefail
      # Proxy endpoint is the vm-rotator SSH tunnel (ssh -L 8000:127.0.0.1:8000 -p 2222).
      PROXY="http://127.0.0.1:8000"
      # Health gate: POST the tiny PONG probe through the message path.
      # GET /v1/models is NOT a health signal — the proxy answers 200 with a
      # static fallback on any upstream error (u0sl) — so only a real
      # /v1/messages round-trip proves the pool is usable.
      if ! "${pkgs.curl}/bin/curl" -sf --max-time 60 -X POST "$PROXY/v1/messages" \
        -H 'Content-Type: application/json' \
        -d '{"model":"mimo-v2.5-free","max_tokens":8,"messages":[{"role":"user","content":"PONG"}]}' >/dev/null; then
        echo "ERROR: vm-rotator proxy message path unhealthy at $PROXY/v1/messages" >&2
        echo "Check: vm-rotator tunnel (ssh -L 8000:127.0.0.1:8000 -p 2222) is up" >&2
        exit 1
      fi
      if ! command -v hermes >/dev/null; then
        echo "ERROR: 'hermes' not on PATH (flake-managed via pkgs/hermes-agent.nix)" >&2
        exit 1
      fi
      export ANTHROPIC_BASE_URL="$PROXY"
      # Provider auth for the rotator-vm entry (home-manager/hermes.nix
      # `key_env: ROTATOR_API_KEY`); explicit env wins, dummy fallback keeps
      # the wrapper runnable without a real key, OPLIRE key file last resort.
      export ROTATOR_API_KEY="''${ROTATOR_API_KEY:-dummy}"
      if [ "$ROTATOR_API_KEY" = "dummy" ] && [ -r /run/secrets/oplire-api-key ]; then
        ROTATOR_API_KEY="$(cat /run/secrets/oplire-api-key)"
        export ROTATOR_API_KEY
      fi
      # Compat export for any env-reading code paths (mirrors hermes-zen).
      export OPLIRE_API_KEY="''${OPLIRE_API_KEY:-$ROTATOR_API_KEY}"
      exec hermes --cli --provider rotator-vm "$@"
    '')

  ];
  # claude-zen model allowlist: exactly the 6 working oplire free-model ids,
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
