# omp (oh-my-pi, can1357 fork of pi) declarative wiring.
#
# Upstream flake provides programs.omp (homeManagerModules.default):
#   programs.omp.settings -> ~/.omp/agent/config.yml (writable copy, not symlink)
# Custom providers live in ~/.omp/agent/models.yml (NOT covered by the module),
# so models.yml ships as a home.file here — same split as pi.nix (settings.json
# managed, auth.json user state).
#
# Provider mirrors home-manager/pi.nix extra-providers.ts: loopback proxy
# over anthropic-messages, key resolved from $MY_API_KEY (exports it at
# runtime; models.yml apiKey uses env-name-or-literal semantics so the
# literal "MY_API_KEY" reads the env first). 6 ids are the working set
# (big-pickle first, nemotron-3.5 excluded: 500s via proxy; jev-1.13-free
# excluded: Decisions-API only chat-unusable) — mirrors pi.nix + opencode.nix.
{ pkgs, inputs, ... }:
{
  imports = [ inputs.omp.homeManagerModules.default ];

  programs.omp = {
    enable = true;
    settings = {
      modelRoles = {
        default = "my-opencode/big-pickle";
      };
      enabledModels = [
        "my-opencode/*"
        "builder-proxy/*"
        "local-proxy/*"
      ];
      startup.quiet = true;
    };
  };

  # Custom provider (see header). apiKey is an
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
      # rotator-vm: dual-VM proxy — VM A :18023, VM B :18024 (omp pinned to
      # B :18024 per 3832; jpm7 put opencode/hermes/pi on A :18023).
      # Same shape as my-opencode above; baseUrl without /v1, env apiKey
      # semantics identical. Window-verified ids only.
      rotator-vm:
        baseUrl: http://127.0.0.1:18024/
        api: anthropic-messages
        apiKey: MY_API_KEY
        models:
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
      # builder-proxy: ip-rotator on 100.64.0.18:8000 over Tailscale.
      # Mirrors remote omp-home local-proxy (openai-completions, auth none);
      # baseUrl points at the builder instead of 127.0.0.1. Live /v1/models
      # advertises only space-bunny-free (proxy gates on real probe); all 11
      # ids hardcoded so the rest reappear when vendor tier allows.
      builder-proxy:
        baseUrl: http://100.64.0.18:8000/v1
        api: openai-completions
        auth: none
        models:
          - id: space-bunny-free
          - id: deepseek-v4-flash-free
          - id: jev-1.13-free
          - id: ling-3.0-flash-fin-free
          - id: longcat-2.5-preview-free
          - id: mimo-v2.5-free
          - id: mimo-v2.6-flash-free
          - id: muse-spark-1.2-contributor-free
          - id: muse-spark-1.3-contributor-free
          - id: nemotron-3-ultra-free
          - id: nemotron-3.5-lightning-free
      # local-proxy: stellar-native ip-rotator pair (ip-rotator-proxy.nix,
      # 127.0.0.1:8000, same fork as the builder). Live 2026-10-01 ~02:00:
      # advertises all 11 ids; all hardcoded so picks survive probe gating.
      local-proxy:
        baseUrl: http://127.0.0.1:8000/v1
        api: openai-completions
        auth: none
        models:
          - id: space-bunny-free
          - id: deepseek-v4-flash-free
          - id: jev-1.13-free
          - id: ling-3.0-flash-fin-free
          - id: longcat-2.5-preview-free
          - id: mimo-v2.5-free
          - id: mimo-v2.6-flash-free
          - id: muse-spark-1.2-contributor-free
          - id: muse-spark-1.3-contributor-free
          - id: nemotron-3-ultra-free
          - id: nemotron-3.5-lightning-free
  '';

  # omp agent state (~/.omp sessions, config.yml rewrites, agent.db)
  # persists via home-manager/persist.nix aggregator (same pattern as .pi),
  # not here — keeps the single-home persist convention.
}
