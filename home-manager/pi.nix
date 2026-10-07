# pi-coding-agent model list (imperative install:
# `nix profile install nixpkgs#pi-coding-agent`, now 0.84.2) — managed
# declaratively via home.file (2026-09-08, pi-models lane).
#
# pi 0.84.2 builds its /model + --list-models display from:
#   - the built-in remote-catalog cache ~/.pi/agent/models-store.json
#     (anthropic=14, deepseek=3; refreshed via `pi update --models`), plus
#   - the static `models:` arrays registered here via pi.registerProvider().
# `models` is NEVER fetched from the endpoint; no models.json exists on this
# install. The 6 ids below are the working set of the proxy /v1/models
# runtime list (big-pickle first, nemotron-3.5 excluded: 500s via proxy;
# jev-1.13-free excluded:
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
  home.packages = [
    # Declarative pi binary (nixpkgs 0.85.1+); supersedes the old imperative
    # `nix profile install nixpkgs#pi-coding-agent`.
    pkgs.pi-coding-agent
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
        // Both provider registrations below resolve to the SAME endpoint: the
        // local systemd SYSTEM service `ip-rotator-proxy.service`
        // (hosts/stellar/services/ip-rotator-proxy.nix), bound on
        // 127.0.0.1:8000 -- NOT a VM tunnel. The old dual-VM topology is gone:
        // :18024 (VM B, ssh -L 18024 -p 2224) refuses connections, and :8080
        // has no listener at all. The rotator-vm NAME survives deliberately:
        // home-manager/hermes.nix registers the provider under that same name
        // and home-manager/programs.nix hardcodes `hermes --provider
        // rotator-vm`, so the name is a cross-tool contract, not a label.
        //
        // pi's anthropic-messages api appends `/v1/messages` to baseUrl, so
        // baseUrl must NOT already contain `/v1` (else -> POST /v1/v1/messages
        // = 404; journal 2026-09-08). The joined route lands on the served
        // POST /v1/messages.
        //
        // Provenance, measured 2026-10-07:
        //   ids           <- GET 127.0.0.1:8000/v1/models
        //   contextWindow <- GET 127.0.0.1:3000/provider (the ONLY source that
        //                    carries lengths; /v1/models is ids only), so no
        //                    window below is guessed:
        //
        //   space-bunny-free                     1048576
        //   longcat-2.5-preview-free             1000000
        //   nemotron-3-ultra-free                1000000
        //   nemotron-3.5-lightning-free           262144
        //   ling-3.1-flash-free                   262144
        //   mimo-v2.6-flash-free                  200000
        //
        // The served set is a DATED SNAPSHOT and it drifts: muse-spark-1.3-
        // contributor-free was served on 2026-10-04 and is gone today. Re-check
        // `curl -s http://127.0.0.1:8000/v1/models` before trusting this list.
        // Ids absent from it are NOT served and fail with an opaque provider
        // error at the prompt; that set previously advertised here included
        // big-pickle, mimo-v2.5-free, muse-spark-1.2/1.3-contributor-free,
        // ling-3.0-flash-fin-free, deepseek-v4-flash-free, jev-1.13-free,
        // glm-4.5-air and glm-4.7-free. All are gone now.
        //
        // Health probe: /v1/models is NOT a health signal (the proxy answers
        // 200 from a static fallback on upstream errors). Only a real round-trip
        // proves health:
        //   curl -X POST http://127.0.0.1:8000/v1/messages -d '{"model":
        //   "mimo-v2.6-flash-free","max_tokens":8,"messages":[{"role":"user",
        //   "content":"PONG"}]}'   -> 200 + PONG
        // space-bunny-free is a reasoning model: it returns 200 with EMPTY text
        // at max_tokens 8, so never probe with it.
        //
        // apiKey "dummy": the proxy enforces no auth, so a real key would only
        // add a secret to the store. maxTokens stays 4096 (the proven-200
        // ceiling, see home-manager/omp.nix for the hang at 65536).
        pi.registerProvider("my-opencode", {
          name: "my-opencode",
          baseUrl: "http://localhost:8000/",
          api: "anthropic-messages",
          apiKey: "dummy",
          models: [
            {
              id: "space-bunny-free",
              name: "space-bunny-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1048576,
              maxTokens: 4096,
            },
            {
              id: "longcat-2.5-preview-free",
              name: "longcat-2.5-preview-free",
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
              contextWindow: 262144,
              maxTokens: 4096,
            },
            {
              id: "ling-3.1-flash-free",
              name: "ling-3.1-flash-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 262144,
              maxTokens: 4096,
            },
            {
              id: "mimo-v2.6-flash-free",
              name: "mimo-v2.6-flash-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 200000,
              maxTokens: 4096,
            },
          ],
        });
        // llm.provider=my-opencode llm.model=mimo-v2.6-flash-free
        // rotator-vm: identical registration under the second name that other
        // tooling selects. Kept separate rather than collapsed because
        // home-manager/pi/settings.json still sets "defaultProvider":
        // "my-opencode" with "enabledModels": ["my-opencode/*"]; deleting this
        // one would strand every pi session on a provider that no longer
        // exists. Same baseUrl, same served ids, same windows.
        pi.registerProvider("rotator-vm", {
          name: "rotator-vm",
          baseUrl: "http://localhost:8000/",
          api: "anthropic-messages",
          apiKey: "dummy",
          models: [
            {
              id: "space-bunny-free",
              name: "space-bunny-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 1048576,
              maxTokens: 4096,
            },
            {
              id: "longcat-2.5-preview-free",
              name: "longcat-2.5-preview-free",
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
              contextWindow: 262144,
              maxTokens: 4096,
            },
            {
              id: "ling-3.1-flash-free",
              name: "ling-3.1-flash-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 262144,
              maxTokens: 4096,
            },
            {
              id: "mimo-v2.6-flash-free",
              name: "mimo-v2.6-flash-free",
              reasoning: true,
              input: ["text", "image"],
              cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
              contextWindow: 200000,
              maxTokens: 4096,
            },
          ],
        });
        // llm.provider=rotator-vm llm.model=mimo-v2.6-flash-free
      }
    '';
  };
}
