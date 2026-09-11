# pi-coding-agent model list (imperative install:
# `nix profile install nixpkgs#pi-coding-agent`, now 0.84.2) — managed
# declaratively via home.file (2026-09-08, pi-models lane).
#
# pi 0.84.2 builds its /model + --list-models display from:
#   - the built-in remote-catalog cache ~/.pi/agent/models-store.json
#     (anthropic=14, deepseek=3; refreshed via `pi update --models`), plus
#   - the static `models:` arrays registered here via pi.registerProvider().
# `models` is NEVER fetched from the endpoint; no models.json exists on this
# install. The 7 ids below are the live oplire :8080 /v1/models runtime list
# (big-pickle first), each in the entry shape of the original kimi-k2.5-free
# entry — the proxy advertises ids only, so kimi's reasoning/input/cost/
# contextWindow/maxTokens values are reused verbatim per entry.
# Built-ins stay unavailable: no Anthropic auth is configured (see auth audit
# in .omo/evidence/pi-models/pi-fix.txt). settings.json already points here
# (`defaultProvider: my-opencode`, `defaultModel: kimi-k2.5-free` stays); this
# module intentionally does NOT manage settings.json or auth.json.
{ pkgs, ... }:
{
  # pi-zen: launch pi with the sops oplire key in its runtime env.
  # Mirrors the hermes-zen/claude-zen pattern (home-manager/programs.nix):
  # preflight :8080, export the key from /run/secrets/oplire-api-key
  # (explicit env wins), then exec the imperative `pi` binary. This backs
  # the `apiKey: "$MY_API_KEY"` provider entry below, which otherwise
  # resolves empty and falls back to the stale key stored in
  # ~/.pi/agent/auth.json (pi-managed user state, intentionally NOT
  # home-managed here). Env takes precedence over auth.json.
  home.packages = [
    (pkgs.writeShellScriptBin "pi-zen" ''
      set -euo pipefail
      # Proxy endpoint must match modules.oplire.daemon.listen (default 127.0.0.1:8080);
      # pi's baseUrl uses the localhost form of the same loopback.
      PROXY="http://127.0.0.1:8080"
      if ! "${pkgs.curl}/bin/curl" -sf --max-time 5 "$PROXY/v1/models" >/dev/null; then
        echo "ERROR: oplire proxy not reachable at $PROXY/v1/models" >&2
        echo "Check: systemctl status oplire-daemon / systemctl --user status opencode-web" >&2
        exit 1
      fi
      if ! command -v pi >/dev/null; then
        echo "ERROR: 'pi' not on PATH (user-installed, not flake-managed)" >&2
        exit 1
      fi
      # API key from sops (/run/secrets/oplire-api-key, group keys readable); explicit env wins.
      export ANTHROPIC_API_KEY="''${ANTHROPIC_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      export OPLIRE_API_KEY="''${OPLIRE_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      export MY_API_KEY="''${MY_API_KEY:-$(cat /run/secrets/oplire-api-key)}"
      exec pi "$@"
    '')
  ];

  home.file.".pi/agent/extensions/extra-providers.ts" = {
    # Replace the hand-created live file on first rebuild (established
    # pattern: programs.nix, agent-manager.nix, bt_lock.nix).
    force = true;
    text = ''
      import { createProvider, openAICompletionsApi } from "@earendil-works/pi-ai";
      import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

      export default function (pi: ExtensionAPI) {
        pi.registerProvider("my-opencode", {
          name: "my-opencode",
          // pi's anthropic-messages api appends `/v1/messages` to baseUrl,
          // so baseUrl must NOT already contain `/v1` (else -> POST
          // /v1/v1/messages = 404; journal 2026-09-08). Joined route lands
          // on the served POST /v1/messages.
          baseUrl: "http://localhost:8080/",
          api: "anthropic-messages",
          apiKey: "$MY_API_KEY",
          models: [
            {
              id: "big-pickle",
              name: "big-pickle",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1000000,
              maxTokens: 4096,
            },
            {
              id: "ling-3.0-flash-fin-free",
              name: "ling-3.0-flash-fin-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1000000,
              maxTokens: 4096,
            },
            {
              id: "mimo-v2.5-free",
              name: "mimo-v2.5-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1000000,
              maxTokens: 4096,
            },
            {
              id: "muse-spark-1.2-contributor-free",
              name: "muse-spark-1.2-contributor-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1000000,
              maxTokens: 4096,
            },
            {
              id: "muse-spark-1.3-contributor-free",
              name: "muse-spark-1.3-contributor-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1000000,
              maxTokens: 4096,
            },
            {
              id: "nemotron-3-ultra-free",
              name: "nemotron-3-ultra-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1000000,
              maxTokens: 4096,
            },
            {
              id: "nemotron-3.5-lightning-free",
              name: "nemotron-3.5-lightning-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1000000,
              maxTokens: 4096,
            },
          ],
        });
        // llm.provider=opencode llm.model=mimo-v2.5-free
      }
    '';
  };
}
