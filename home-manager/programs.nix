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

    # Hermes Agent via the local ip-rotator proxy (systemd service
    # ip-rotator-proxy.service on 127.0.0.1:8000,
    # hosts/stellar/services/ip-rotator-proxy.nix).
    # Model selection is config-driven via home-manager/hermes.nix provider
    # `rotator-vm` (`default_model: mimo-v2.6-flash-free`); --provider selects
    # it since hermes supports the --provider flag (verified via --help).
    # Launches the classic REPL (`--cli`), matching hermes-zen.
    (writeShellScriptBin "hermes-zen-vm" ''
      set -euo pipefail
      # Proxy endpoint is the local ip-rotator proxy (ip-rotator-proxy.service).
      PROXY="http://127.0.0.1:8000"
      # Health gate: POST the tiny PONG probe through the message path.
      # GET /v1/models is NOT a health signal — the proxy answers 200 with a
      # static fallback on any upstream error (u0sl) — so only a real
      # /v1/messages round-trip proves the pool is usable.
      # Probe space-bunny-free. Measured 2026-10-08: 8/8 HTTP 200, none of
      # them touching the session fallback. It is the ONLY direct-path id --
      # the proxy logs "not served directly but is reachable via session
      # upstream" for every other advertised id, and that fallback served 19
      # requests against 294 failures over 24h (~6%). Gating on the direct
      # path is the point: a probe that rides the broken fallback would put
      # hermes's launch behind a ~6% coin flip.
      # bd my-little-flake-tvem.
      # The gate ran on mimo-v2.6-flash-free, the worst id in the set, and
      # failed 5/5 consecutive runs while the pool was demonstrably healthy,
      # so hermes refused to launch. Fixing the id is the whole change.
      #
      # The response BODY is deliberately not asserted, but NOT because this
      # id returns nothing: with the prompt "reply with PONG" it answers 200
      # with real text and usage output_tokens=4 at max_tokens 8 AND 32
      # (measured 2026-10-08). It returns an empty body to the bare prompt
      # "PONG", so the body is prompt-dependent here, not a dead provider --
      # do not "fix" this by asserting a non-empty body: that pushed an
      # earlier attempt onto a session-backed id and reintroduced the ~6%
      # failure this change exists to remove.
      #
      # Why a bare 200 is still a real signal, unlike the /v1/models 200
      # rejected above: /v1/models is answered LOCALLY by a static fallback
      # without ever contacting Zen, while this 200 is a completed upstream
      # round-trip to Zen through the proxy. Same status code, different
      # provenance -- the status alone proves the message path reached Zen.
      #
      # Retries cover transient network/WARP faults only (egress rotates every
      # 300s), not a genuinely dead model. Do not reintroduce a
      # `curl ... | grep -q` body check to make this stricter: under
      # `set -o pipefail` SIGPIPE (141) can surface when grep exits early on a
      # large body, which would take the else branch on a good response.
      # Latent and timing-dependent, not observed on this probe; avoided
      # structurally by not piping.
      PROBE_OK=0
      for _attempt in 1 2 3; do
        if "${pkgs.curl}/bin/curl" -sf --max-time 60 -X POST "$PROXY/v1/messages" \
          -H 'Content-Type: application/json' \
          -d '{"model":"space-bunny-free","max_tokens":8,"messages":[{"role":"user","content":"reply with PONG"}]}' \
          >/dev/null 2>&1; then
          PROBE_OK=1
          break
        fi
        sleep 2
      done
      if [ "$PROBE_OK" -ne 1 ]; then
        echo "ERROR: ip-rotator proxy message path unhealthy at $PROXY/v1/messages" >&2
        echo "Check: systemctl status ip-rotator-proxy.service (local pool on :8000)" >&2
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
