# pi-coding-agent model list (imperative install:
# `nix profile install nixpkgs#pi-coding-agent`, now 0.84.2) — managed
# declaratively via home.file (2026-09-08, pi-models lane).
#
# pi 0.84.2 builds its /model + --list-models display from:
#   - the built-in remote-catalog cache ~/.pi/agent/models-store.json
#     (anthropic=14, deepseek=3; refreshed via `pi update --models`), plus
#   - the static `models:` arrays registered here via pi.registerProvider().
# `models` is NEVER fetched from the endpoint; no models.json exists on this
# install. The 6 ids below are the working set of the live oplire :8080
# /v1/models runtime list (big-pickle first, nemotron-3.5 excluded: 500s
# via proxy, r6g — mirrors home-manager/opencode.nix; jev-1.13-free excluded:
# TypeSafe System One decision model, tool=False/reason=False, Decisions API
# only, unusable for chat — bkuc 2026-09-20), each in the entry shape of the original kimi-k2.5-free
# entry — the proxy advertises ids only, so kimi's reasoning/input/cost/
# values are reused verbatim per entry except contextWindow, which tracks the
# live :3000 figures (verified 2026-09-20).
# Built-ins stay unavailable: no Anthropic auth is configured (see auth audit
# in .omo/evidence/pi-models/pi-fix.txt).
# settings.json IS managed here (packages/skills/theme/defaults); auth.json
# stays pi-managed user state. Local extensions (guard/nix-verify/notify),
# the stellar-stylix theme, global AGENTS.md, and /verify + /review prompts
# ship as home.file sources under ./pi/. Package installs (`pi install ...`)
# converge into the settings `packages` array — add new packages there, not
# imperatively, so rebuilds reproduce them.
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
    # Declarative pi binary (nixpkgs 0.85.1+); supersedes the old imperative
    # `nix profile install nixpkgs#pi-coding-agent`. pi-zen below still execs
    # `pi` from PATH.
    pkgs.pi-coding-agent
    (pkgs.writeShellScriptBin "pi-zen" ''
      set -euo pipefail
      # Proxy endpoint must match modules.oplire.daemon.listen (default 127.0.0.1:8080);
      # pi's baseUrl uses the localhost form of the same loopback.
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

  # Advanced layer (pi-beads + awesome-pi picks, my-little-flake-y7e):
  # settings (packages/skills/theme/defaults) + global AGENTS bridge +
  # stellar-stylix theme + guard/nix-verify/notify extensions + prompts.
  # Opencode skills are reused by path (settings `skills` array) — no copies.
  # workflow-audit stays excluded: opencode-specific audit surface, plus its
  # description needs quoting to parse as strict YAML (fixed at the
  # opencode/workflow-audit/SKILL.md source; live store file refreshes on rebuild).
  home.file.".pi/agent/settings.json" = {
    force = true;
    source = ./pi/settings.json;
  };
  home.file.".pi/agent/AGENTS.md" = {
    force = true;
    source = ./pi/AGENTS.md;
  };
  home.file.".pi/agent/themes/stellar-stylix.json" = {
    force = true;
    source = ./pi/stellar-stylix.json;
  };
  home.file.".pi/agent/extensions/guard.ts" = {
    force = true;
    source = ./pi/extensions/guard.ts;
  };
  home.file.".pi/agent/extensions/nix-verify.ts" = {
    force = true;
    source = ./pi/extensions/nix-verify.ts;
  };
  home.file.".pi/agent/extensions/notify.ts" = {
    force = true;
    source = ./pi/extensions/notify.ts;
  };
  home.file.".pi/agent/prompts/verify.md" = {
    force = true;
    source = ./pi/prompts/verify.md;
  };
  home.file.".pi/agent/prompts/review.md" = {
    force = true;
    source = ./pi/prompts/review.md;
  };
  # Shared MCP bridge for pi-mcp-adapter (lazy-start proxy tools).
  # Secret-free servers only: grafana/postgres stay opencode-side (tokens
  # come from process env there, never the store).
  home.file.".config/mcp/mcp.json" = {
    force = true;
    source = ./pi/mcp.json;
  };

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
              contextWindow: 200000,
              maxTokens: 4096,
            },
            {
              id: "ling-3.0-flash-fin-free",
              name: "ling-3.0-flash-fin-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 262144,
              maxTokens: 4096,
            },
            {
              id: "mimo-v2.5-free",
              name: "mimo-v2.5-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 200000,
              maxTokens: 4096,
            },
            {
              id: "muse-spark-1.2-contributor-free",
              name: "muse-spark-1.2-contributor-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1048576,
              maxTokens: 4096,
            },
            {
              id: "muse-spark-1.3-contributor-free",
              name: "muse-spark-1.3-contributor-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1048576,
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
          ],
        });
        // llm.provider=opencode llm.model=mimo-v2.5-free
        // rotator-vm: dual-VM proxy, VM B primary on :18024 (stopgap 2026-09-23)
        // (host ssh -L 18024 -p 2224; A :18023 dead).
        // Same shape as above;
        // baseUrl without /v1, dummy key (proxy auth ungated). Window-verified ids only.
        pi.registerProvider("rotator-vm", {
          name: "rotator-vm",
          baseUrl: "http://localhost:18024/",
          api: "anthropic-messages",
          apiKey: "dummy",
          models: [
            {
              id: "mimo-v2.5-free",
              name: "mimo-v2.5-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 200000,
              maxTokens: 4096,
            },
            {
              id: "muse-spark-1.3-contributor-free",
              name: "muse-spark-1.3-contributor-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1048576,
              maxTokens: 4096,
            },
            {
              id: "muse-spark-1.2-contributor-free",
              name: "muse-spark-1.2-contributor-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1048576,
              maxTokens: 4096,
            },
            {
              id: "ling-3.0-flash-fin-free",
              name: "ling-3.0-flash-fin-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 262144,
              maxTokens: 4096,
            },
          ],
        });
        // llm.provider=rotator-vm llm.model=mimo-v2.5-free
      }
    '';
  };
}
