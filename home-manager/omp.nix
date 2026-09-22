# omp (oh-my-pi, can1357 fork of pi) declarative wiring.
#
# Upstream flake provides programs.omp (homeManagerModules.default):
#   programs.omp.settings -> ~/.omp/agent/config.yml (writable copy, not symlink)
# Custom providers live in ~/.omp/agent/models.yml (NOT covered by the module),
# so models.yml ships as a home.file here — same split as pi.nix (settings.json
# managed, auth.json user state).
#
# Provider mirrors home-manager/pi.nix extra-providers.ts: oplire :8080 proxy
# over anthropic-messages, key resolved from $MY_API_KEY (omp-zen exports it
# from /run/secrets/oplire-api-key; models.yml apiKey uses env-name-or-literal
# semantics so the literal "MY_API_KEY" reads the env first). 6 ids are the
# working set of the live :8080 /v1/models list (big-pickle first,
# nemotron-3.5 excluded: 500s via proxy; jev-1.13-free excluded: Decisions-API
# only chat-unusable) — mirrors pi.nix + opencode.nix.
{ pkgs, inputs, ... }:
{
  imports = [ inputs.omp.homeManagerModules.default ];

  programs.omp = {
    enable = true;
    settings = {
      modelRoles = {
        default = "my-opencode/big-pickle";
      };
      enabledModels = [ "my-opencode/*" ];
      startup.quiet = true;
    };
  };

  # omp-zen: launch omp with the sops oplire key in its runtime env.
  # Mirrors the pi-zen/hermes-zen/claude-zen pattern: preflight :8080,
  # export the key from /run/secrets/oplire-api-key (explicit env wins),
  # then exec the flake-provided `omp` binary.
  home.packages = [
    (pkgs.writeShellScriptBin "omp-zen" ''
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
      if ! command -v omp >/dev/null; then
        echo "ERROR: 'omp' not on PATH (programs.omp not active)" >&2
        exit 1
      fi
      # API key from sops (/run/secrets/oplire-api-key, group keys readable); explicit env wins.
      export ANTHROPIC_API_KEY="''${ANTHROPIC_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      export OPLIRE_API_KEY="''${OPLIRE_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      export MY_API_KEY="''${MY_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      exec omp "$@"
    '')
  ];

  # Custom provider for the oplire proxy (see header). apiKey is an
  # env-var-name-or-literal: resolves $MY_API_KEY at request time.
  home.file.".omp/agent/models.yml".text = ''
    providers:
      my-opencode:
        baseUrl: http://localhost:8080/
        api: anthropic-messages
        apiKey: MY_API_KEY
        models:
          - id: big-pickle
            name: big-pickle
            reasoning: true
            input: [text, image]
            contextWindow: 200000
            maxTokens: 4096
          - id: ling-3.0-flash-fin-free
            name: ling-3.0-flash-fin-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.5-free
            name: mimo-v2.5-free
            reasoning: true
            input: [text, image]
            contextWindow: 200000
            maxTokens: 4096
          - id: muse-spark-1.2-contributor-free
            name: muse-spark-1.2-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: muse-spark-1.3-contributor-free
            name: muse-spark-1.3-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: nemotron-3-ultra-free
            name: nemotron-3-ultra-free
            reasoning: true
            input: [text, image]
            contextWindow: 1000000
            maxTokens: 4096
          # rotator-vm: vm-rotator proxy (:8000 tunnel). Window-verified ids only.
          - id: mimo-v2.5-free
            name: mimo-v2.5-free
            reasoning: true
            input: [text, image]
            contextWindow: 200000
            maxTokens: 4096
          - id: muse-spark-1.3-contributor-free
            name: muse-spark-1.3-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: muse-spark-1.2-contributor-free
            name: muse-spark-1.2-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: ling-3.0-flash-fin-free
            name: ling-3.0-flash-fin-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
  '';

  # omp agent state (~/.omp sessions, config.yml rewrites, agent.db)
  # persists via home-manager/persist.nix aggregator (same pattern as .pi),
  # not here — keeps the single-home persist convention.
}
