{ pkgs, ... }:
{
  home.packages = with pkgs; [
    mcp-nixos
    cloudflare-warp
    oh-my-logo
    color-banner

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
    psmisc # fuser, killall, pstree
    htop
    smartmontools
    perf
    vscode-extensions.vadimcn.vscode-lldb

    # zathura # pdf

    deskmat
    # battery-profiles todo 8: manual tier switching CLI (tlp bat|ac only)
    power-tier-switch

    # --- beads ecosystem ---
    bun # bun runtime for opencode-benchmark-dashboard
    sops-mcp # MCP server for SOPS/age secrets (custom derivation, stdio)
    # omp's mnemopi embed server (fastembed -> onnxruntime_binding.node)
    # dlopens libstdc++.so.6; the prebuilt binary has no RPATH for it and the
    # stock glibc loader ignores nix-ld. --suffix keeps any caller-provided path.
    # Also pins pi-knowledge env (auto-inject, Node 22 for its model worker); freshness is owned by the omp-knowledge-refresh user timer, not per-session watchers.
    (symlinkJoin {
      name = "oh-my-pi-libstdcxx-${oh-my-pi.version}";
      paths = [ oh-my-pi ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/omp \
          --suffix LD_LIBRARY_PATH : ${
            lib.makeLibraryPath [
              stdenv.cc.cc.lib
              zlib
            ]
          } \
          --set PI_KNOWLEDGE_AUTO_INJECT true \
          --set PI_KNOWLEDGE_NODE_PATH ${nodejs_22}/bin/node \
          --set-default PI_FORCE_IMAGE_PROTOCOL kitty \
          --set-default PI_NO_KITTY_PLACEHOLDERS 1
      '';
      inherit (oh-my-pi) meta;
    })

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

    # opencode 2.x. The old 1.x copy that used to be `nix profile install`ed
    # into ~/.nix-profile (and shadowed this in PATH) has been removed with
    # `nix profile remove opencode`.
    # `opencode2` is kept as an alias that always resolves to this package.
    opencode
    (writeShellScriptBin "opencode2" ''
      exec ${lib.getExe opencode} "$@"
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
