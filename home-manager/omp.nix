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
      # Mirrors local-proxy below (openai-completions, auth none); baseUrl points
      # at the builder instead of 127.0.0.1.
      #
      # Same list as local-proxy below; both run the same proxy fork, so both
      # get the session-fallback upstream that makes the free ids servable.
      builder-proxy:
        baseUrl: http://100.64.0.18:8000/v1
        api: openai-completions
        auth: none
        models:
          - id: space-bunny-free
            name: space-bunny-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: deepseek-v4-flash-free
            name: deepseek-v4-flash-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: jev-1.13-free
            name: jev-1.13-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: ling-3.0-flash-fin-free
            name: ling-3.0-flash-fin-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: longcat-2.5-preview-free
            name: longcat-2.5-preview-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.5-free
            name: mimo-v2.5-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.6-flash-free
            name: mimo-v2.6-flash-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: muse-spark-1.2-contributor-free
            name: muse-spark-1.2-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: muse-spark-1.3-contributor-free
            name: muse-spark-1.3-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: nemotron-3-ultra-free
            name: nemotron-3-ultra-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: nemotron-3.5-lightning-free
            name: nemotron-3.5-lightning-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
      # local-proxy: stellar-native ip-rotator pair (ip-rotator-proxy.nix,
      # 127.0.0.1:8000, same fork as the builder).
      #
      # Advertise ONLY what the proxy actually serves. It used to hardcode all
      # 11 candidate ids "so picks survive probe gating" -- but that inverted
      # the gate: the proxy's /v1/models advertises a model only after a real
      # 200 probe (probe_model in server.py), and as of the 2026-09-16 Zen
      # policy change upstream refuses every free id but space-bunny-free with
      # 403 FreeTierError ("can only be used from within OpenCode"). Listing the
      # other ids here let the client pick a model the proxy cannot serve, so
      # every such pick died with an opaque 403 -- including subagent spawns,
      # which selected local-proxy/longcat-2.5-preview-free and failed 6/7.
      #
      # The proxy re-serves Zen free-tier refusals through a local opencode
      # session (zen_session.py in the vendored proxy source), so all 11 ids are
      # listed again: the 403 that made them unusable was a verdict on the
      # direct HTTP route, not on the models themselves.
      #
      # Before that fallback existed, hardcoding these ids inverted the proxy's
      # own /v1/models gate -- an id advertised there is a promise, backed by a
      # real 200 probe -- and every pick that could not be honoured died with
      # an opaque 403. Keep this list in step with the proxy's /v1/models.
      local-proxy:
        baseUrl: http://127.0.0.1:8000/v1
        api: openai-completions
        auth: none
        models:
          - id: space-bunny-free
            name: space-bunny-free
            reasoning: true
            input: [text, image]
            contextWindow: 1048576
            maxTokens: 4096
          - id: deepseek-v4-flash-free
            name: deepseek-v4-flash-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: jev-1.13-free
            name: jev-1.13-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: ling-3.0-flash-fin-free
            name: ling-3.0-flash-fin-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: longcat-2.5-preview-free
            name: longcat-2.5-preview-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.5-free
            name: mimo-v2.5-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.6-flash-free
            name: mimo-v2.6-flash-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: muse-spark-1.2-contributor-free
            name: muse-spark-1.2-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: muse-spark-1.3-contributor-free
            name: muse-spark-1.3-contributor-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: nemotron-3-ultra-free
            name: nemotron-3-ultra-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: nemotron-3.5-lightning-free
            name: nemotron-3.5-lightning-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
  '';

  # omp agent state (~/.omp sessions, config.yml rewrites, agent.db)
  # persists via home-manager/persist.nix aggregator (same pattern as .pi),
  # not here — keeps the single-home persist convention.
}
