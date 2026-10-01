# Hermes Agent (NousResearch/hermes-agent) — declarative install + rotator-vm wiring.
#
# Package comes from pkgs/hermes-agent.nix (v0.21.1, tag v2026.9.7),
# registered in pkgs/default.nix (pattern: home-manager/agent-manager.nix).
# Single named provider `rotator-vm` (Anthropic-messages transport over the
# dual-VM rotator proxy :18024); no other provider configured, so no Anthropic
# login surface exists. The key flows at runtime only via the ROTATOR_API_KEY
# env var (exported by the hermes-zen-vm wrapper, dummy fallback) — never
# written to the store, the config, or anywhere else on disk. key_cmd is deliberately NOT
# used: it mints a CommandTokenSource object that the default path resolves
# but the model-switch/aux path crashes on
# (agent/auxiliary_client.py:4548 `(req.explicit_api_key or "").strip()` ->
# AttributeError; switch-fix 2026-09-08).
# Static `models:` allowlist = the 5 working proxy ids, mimo-v2.5-free default
# (exclusions noted in the models block below). Transport fallback (chat_completions) and discovery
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
      # Managed by home-manager/hermes.nix. Auth resolves at runtime via
      # key_env (reads env, never a file); see the hermes-zen-vm wrapper in
      # home-manager/programs.nix.
      model:
        default: mimo-v2.5-free
        provider: rotator-vm
      providers:
        rotator-vm:
          api: http://127.0.0.1:18024/v1
          transport: anthropic_messages
          key_env: "ROTATOR_API_KEY"
          default_model: mimo-v2.5-free
          models:
            # Exclusions: nemotron-3.5-lightning-free (500s-prone);
            # jev-1.13-free (TypeSafe decision model, no chat/tools, bkuc 2026-09-20).
            ling-3.0-flash-fin-free: {}
            mimo-v2.5-free: {}
            muse-spark-1.2-contributor-free: {}
            muse-spark-1.3-contributor-free: {}
            nemotron-3-ultra-free: {}
    '';
  };
}
