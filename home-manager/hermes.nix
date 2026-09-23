# Hermes Agent (NousResearch/hermes-agent) — declarative install + oplire wiring.
#
# Package comes from pkgs/hermes-agent.nix (v0.21.1, tag v2026.9.7),
# registered in pkgs/default.nix (pattern: home-manager/agent-manager.nix).
# Single named provider `oplire` (Anthropic-messages transport over the local
# oplire proxy :8080); no other provider configured, so no Anthropic login
# surface exists. The key flows at runtime only via the OPLIRE_API_KEY env var
# (exported by the hermes-zen wrapper from the sops file) — never written to
# the store, the config, or anywhere else on disk. key_cmd is deliberately NOT
# used: it mints a CommandTokenSource object that the default path resolves
# but the model-switch/aux path crashes on
# (agent/auxiliary_client.py:4548 `(req.explicit_api_key or "").strip()` ->
# AttributeError; switch-fix 2026-09-08).
# Static `models:` allowlist = the 6 working proxy ids, big-pickle default
# (first proxy id; nemotron-3.5 excluded: 500s via proxy, jev-1.13 excluded:
# decision model — see models block below). Transport fallback (chat_completions) and discovery
# checks belong to the live verify lane.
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
      # Managed by home-manager/hermes.nix. Secrets live ONLY in
      # /run/secrets/oplire-api-key (sops); the hermes-zen wrapper exports
      # them as OPLIRE_API_KEY at runtime (key_env reads env, never a file).
      model:
        default: big-pickle
        provider: oplire
      providers:
        oplire:
          api: http://127.0.0.1:8080/v1
          transport: anthropic_messages
          key_env: "OPLIRE_API_KEY"
          default_model: big-pickle
          models:
            # nemotron-3.5-lightning-free excluded: 500s via proxy (r6g,
            # mirrors home-manager/opencode.nix). jev-1.13-free excluded:
            # TypeSafe decision model, no chat/tools (bkuc 2026-09-20).
            big-pickle: {}
            ling-3.0-flash-fin-free: {}
            mimo-v2.5-free: {}
            muse-spark-1.2-contributor-free: {}
            muse-spark-1.3-contributor-free: {}
            nemotron-3-ultra-free: {}
        rotator-vm:
          api: http://127.0.0.1:18024/v1
          transport: anthropic_messages
          key_env: "ROTATOR_API_KEY"
          default_model: mimo-v2.5-free
          models:
            # Same exclusions as oplire above: nemotron-3.5-lightning-free
            # excluded (500s via proxy, r6g); jev-1.13-free excluded
            # (TypeSafe decision model, no chat/tools, bkuc 2026-09-20).
            ling-3.0-flash-fin-free: {}
            mimo-v2.5-free: {}
            muse-spark-1.2-contributor-free: {}
            muse-spark-1.3-contributor-free: {}
            nemotron-3-ultra-free: {}
    '';
  };
}
