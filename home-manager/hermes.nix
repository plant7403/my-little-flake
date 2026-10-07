# Hermes Agent (NousResearch/hermes-agent) — declarative install + rotator-vm wiring.
#
# Package comes from pkgs/hermes-agent.nix (v0.21.1, tag v2026.9.7),
# registered in pkgs/default.nix (pattern: home-manager/agent-manager.nix).
# Single named provider `rotator-vm` (Anthropic-messages transport over the
# local systemd `ip-rotator-proxy.service` on 127.0.0.1:8000 — hosts/stellar/
# services/ip-rotator-proxy.nix); no other provider configured, so no Anthropic
# login surface exists. The key flows at runtime only via the ROTATOR_API_KEY
# env var (exported by the hermes-zen-vm wrapper, dummy fallback) — never
# written to the store, the config, or anywhere else on disk. key_cmd is deliberately NOT
# used: it mints a CommandTokenSource object that the default path resolves
# but the model-switch/aux path crashes on
# (agent/auxiliary_client.py:4548 `(req.explicit_api_key or "").strip()` ->
# AttributeError; switch-fix 2026-09-08).
# Static `models:` allowlist = the ids the pool actually serves, all 6 of them,
# mimo-v2.6-flash-free default (exclusions noted in the models block below).
# Transport fallback (chat_completions) and discovery checks belong to the live verify lane.
{ pkgs, ... }:
{
  home.packages = [
    pkgs.hermes-agent
  ];

  home.file.".hermes/config.yaml" = {
    # Replace any hand-created file on first rebuild (established pattern:
    # programs.nix, agent-manager.nix, pi.nix).
    force = true;
    text = ''
      # Managed by home-manager/hermes.nix. Auth resolves at runtime via
      # key_env (reads env, never a file); see the hermes-zen-vm wrapper in
      # home-manager/programs.nix.
      model:
        default: mimo-v2.6-flash-free
        provider: rotator-vm
      providers:
        rotator-vm:
          api: http://127.0.0.1:8000/v1
          transport: anthropic_messages
          key_env: "ROTATOR_API_KEY"
          default_model: mimo-v2.6-flash-free
          models:
            # Exclusions -- ids GET 127.0.0.1:8000/v1/models does not
            # advertise (measured 2026-10-07), so a session landing on one
            # gets an opaque provider error at the prompt:
            # big-pickle, mimo-v2.5-free (superseded by mimo-v2.6-flash-free;
            # 502 upstream_unauthorized), muse-spark-1.2-contributor-free,
            # ling-3.0-flash-fin-free (superseded by ling-3.1-flash-free),
            # deepseek-v4-flash-free, jev-1.13-free (TypeSafe decision model,
            # no chat/tools, bkuc 2026-09-20), glm-4.5-air, glm-4.7-free.
            # muse-spark-1.3-contributor-free is a separate case and is NOT
            # in this list: the pool still routes it, but it is unadvertised
            # and flaky (n=3 on 2026-10-07 gave 200, then two dropped
            # connections; one earlier draw gave 503 upstream_error).
            # home-manager/omp.nix local-proxy still carries it -- the
            # served set drifts, so re-measure before trusting either list.
            # Served-but-caveated: nemotron-3.5-lightning-free had transient
            # 403 policy refusals (cleared 2026-10-03, omp.nix bd
            # my-little-flake-6goz); space-bunny-free is a reasoning model
            # that returns empty text at tiny max_tokens, so it is never the
            # health probe (mimo-v2.6-flash-free is).
            ling-3.1-flash-free: {}
            longcat-2.5-preview-free: {}
            mimo-v2.6-flash-free: {}
            nemotron-3-ultra-free: {}
            nemotron-3.5-lightning-free: {}
            space-bunny-free: {}
    '';
  };
}
