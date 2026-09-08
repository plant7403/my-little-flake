# Hermes Agent (NousResearch/hermes-agent) — declarative install + oplire wiring.
#
# Package comes from pkgs/hermes-agent.nix (v0.21.1, tag v2026.9.7),
# registered in pkgs/default.nix (pattern: home-manager/agent-manager.nix).
# Single named provider `oplire` (Anthropic-messages transport over the local
# oplire proxy :8080); no other provider configured, so no Anthropic login
# surface exists. The key flows at runtime only via key_cmd reading the sops
# file — never written to the store, the config, or anywhere else on disk.
# Static `models:` allowlist = exactly the 7 proxy ids, big-pickle default
# (first proxy id). Transport fallback (chat_completions) and discovery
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
      # /run/secrets/oplire-api-key (sops); key_cmd reads them at runtime.
      model:
        default: big-pickle
        provider: oplire
      providers:
        oplire:
          api: http://127.0.0.1:8080/v1
          transport: anthropic_messages
          key_cmd: "cat /run/secrets/oplire-api-key"
          default_model: big-pickle
          models:
            big-pickle: {}
            ling-3.0-flash-fin-free: {}
            mimo-v2.5-free: {}
            muse-spark-1.2-contributor-free: {}
            muse-spark-1.3-contributor-free: {}
            nemotron-3-ultra-free: {}
            nemotron-3.5-lightning-free: {}
    '';
  };
}
