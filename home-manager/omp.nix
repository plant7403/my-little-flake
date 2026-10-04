# omp (oh-my-pi, can1357 fork of pi) declarative wiring.
#
# Upstream flake provides programs.omp (homeManagerModules.default):
#   programs.omp.settings -> ~/.omp/agent/config.yml (writable copy, not symlink)
# Custom providers live in ~/.omp/agent/models.yml (NOT covered by the module),
# so models.yml ships as a home.file here — same split as pi.nix (settings.json
# managed, auth.json user state).
#
# Provider is local-proxy only (single provider, 2026-10-04): the 7 ids are
# exactly the proxy's advertised set, contextWindow per id measured from the
# local opencode registry (GET 127.0.0.1:3000/provider, limit.context) --
# neither /v1/models nor the upstream registry carries lengths. Default role
# is local-proxy/space-bunny-free (verified-200 streaming). See the
# local-proxy block for the matrix and bd my-little-flake-6goz.
{ pkgs, inputs, ... }:
{
  imports = [ inputs.omp.homeManagerModules.default ];

  programs.omp = {
    enable = true;
    settings = {
      # Every role the harness actually references. Before this, only
      # `default` was declared: scout/sonic (`@smol`), reviewer (`@slow`),
      # task.md (`@task`), cycleOrder [smol default slow], and the
      # --smol/--slow/--plan flags all fell back to default silently --
      # meaning scouting runs burned the 1M primary instead of a fast
      # flash model. Assignments below are all served ids (see matrix).
      modelRoles = {
        # Was "my-opencode/big-pickle" -- a local opencode instance on :8080 that
        # nothing binds (curl 000 in ~10ms, no listener). So the DEFAULT role
        # pointed at a dead endpoint: any session or subagent spawn that did not
        # pass an explicit --model failed instantly. Repointed at the only
        # provider with a verified-200 model today. See the local-proxy block
        # for the measured matrix and bd my-little-flake-6goz.
        default = "local-proxy/space-bunny-free";
        # Fast path: scout + sonic agents, Ctrl+P cycle, --smol. Flash tier,
        # smallest window (200k) -- fits short scouting turns, never the
        # model you want holding a 500k session.
        smol = "local-proxy/mimo-v2.6-flash-free";
        # Depth path: reviewer agent, Ctrl+P cycle, --slow. 1M window holds
        # the whole diff under review.
        slow = "local-proxy/muse-spark-1.3-contributor-free";
        # Architecture: --plan / --plan-yolo. Same 1M reasoning model as
        # slow; planning is review-shaped work.
        plan = "local-proxy/muse-spark-1.3-contributor-free";
        # General worker (task.md `model: @task`, task.* overrides): same
        # class as default, deliberately -- a worker that can't hold the
        # session context it was spawned from is a silent downgrade.
        task = "local-proxy/space-bunny-free";
        # `omp commit`: diff summarization, low-context by construction.
        commit = "local-proxy/mimo-v2.6-flash-free";
      };
      enabledModels = [
        "local-proxy/*"
      ];
      startup.quiet = true;
    };
  };

  # Custom provider (see header). The proxy takes no auth, hence the dummy
  # key below rather than the unset MY_API_KEY (apiKey is
  # env-var-name-or-literal, resolved at request time).
  #
  # my-opencode was removed 2026-10-04. It pointed at the same stellar-local
  # ip-rotator proxy as local-proxy, with 5 ids duplicating local-proxy's --
  # 4 of them with DIVERGENT contextWindow values (sparks 1048576 here vs
  # 262144 there, mimo-v2.5 200000 vs 262144). Omp fuzzy-matches unqualified
  # names across providers, so the window governing a session depended on
  # resolution order: overstuff risk one way, premature compaction the other,
  # both silent. One provider, one value per id. Its 401-on-anthropic-route
  # history (bd my-little-flake-65er, my-little-flake-erh5) is moot: the
  # provider is gone, and local-proxy always used the openai route.
  home.file.".omp/agent/models.yml".text = ''
    providers:
      # rotator-vm was removed 2026-10-03. It was the fourth duplicate of this
      # provider on this host, and every copy was broken differently:
      #   - this one: pointed at the local proxy on the anthropic wire format,
      #     which returns 401 for EVERY model (checked 2026-10-03: mimo-v2.5-free,
      #     big-pickle, space-bunny-free all 401 -- not model-specific).
      #   - its 4 models were a strict subset of local-proxy's, same baseUrl,
      #     so it shadowed working ids for no added capability.
      #   - the reason recorded for keeping it was FALSE. The old comment said
      #     "kept because `hermes --provider rotator-vm` depends on it", but
      #     hermes never reads this file: grep for `models\.yml` across
      #     hermes-agent-0.21.1/site-packages returns zero matches. hermes
      #     resolves providers from its own ~/.hermes/config.yaml.
      # Duplicated ids are not cosmetic -- with them, an unqualified model name
      # can resolve to whichever provider the parser picks first, and the
      # shadowed one may be the broken one. That is what got builder-proxy
      # deleted on 2026-10-02, for the same reason.
      # Verified before removal: 0 live omp processes pin a rotator-vm model.
      #   bd my-little-flake-65er, my-little-flake-5jvl.
      # builder-proxy was removed 2026-10-02. It pointed at the remote nix
      # builder c2r19s1 (100.64.0.18:8000 over Tailscale) and declared a model
      # list byte-identical to local-proxy below. That combination was a trap:
      #
      #  - `omp --model space-bunny-free` fuzzy-matches across providers, and
      #    with duplicate ids it could resolve to builder-proxy. An unqualified
      #    model name was not safe to use.
      #  - When c2r19s1 is offline the failure is SILENT. Packets are dropped,
      #    so the TCP connect hangs in SYN-SENT indefinitely: no HTTP status, no
      #    errorMessage in the session jsonl, no retry counter, no timeout. The
      #    agent just displays "Working..." forever while burning CPU. Observed
      #    7+ minutes on a one-line prompt.
      #  - c2r19s1 has been offline ~17h, and its models duplicate local ones,
      #    so it bought no redundancy while guaranteeing a hang.
      #
      # Restore only when the host is actually reachable, and namespace the ids
      # (e.g. builder-space-bunny-free) so they can never shadow local-proxy:
      #   git log -p -- home-manager/omp.nix | grep -n 'builder-proxy'
      # See bd my-little-flake-4c8b.

      # local-proxy: stellar-native ip-rotator pair (ip-rotator-proxy.nix,
      # 127.0.0.1:8000, same fork as the builder).
      #
      # Advertise ONLY ids the proxy serves, with windows from the ONLY source
      # that knows them: GET 127.0.0.1:3000/provider (local opencode registry,
      # connected providers), limit.context per id. Neither /v1/models nor the
      # upstream public registry (opencode.ai/zen/v1/models) carries lengths --
      # ids only -- so every window below is registry-measured, none guessed.
      # Measured 2026-10-04:
      #
      #   space-bunny-free                   1048576
      #   muse-spark-1.3-contributor-free    1048576
      #   longcat-2.5-preview-free           1000000
      #   nemotron-3-ultra-free              1000000
      #   nemotron-3.5-lightning-free          262144
      #   ling-3.1-flash-free                  262144
      #   mimo-v2.6-flash-free                 200000
      #
      # Corrections this implies over the previous list: the sparks were
      # 262144 (4x UNDER the true 1048576 -- every spark session compacted
      # prematurely); longcat and nemotron-3-ultra likewise 262144 vs a true
      # 1000000; mimo-v2.6 was 262144 vs a true 200000 (overstuff risk).
      # Dropped ids are not served at all: big-pickle, mimo-v2.5-free,
      # deepseek-v4-flash-free, muse-spark-1.2-contributor-free,
      # ling-3.0-flash-fin-free (superseded by ling-3.1-flash-free -- rename
      # confirmed: 3.0 absent from /v1/models, 3.1 advertised). A session
      # landing on a dropped id gets an opaque provider error at the prompt.
      #
      # Streaming history, kept because it recurs: the 2026-10-02 403s on
      # longcat/nemotron-ultra/nemotron-lightning were transient policy
      # refusals, cleared by 2026-10-03 (all three streamed 200, SSE deltas
      # parsed). 429s are transient rate limits that fail fast and loudly --
      # kept as the fallback tier. jev-1.13-free upstream-500s (proxy retries
      # 3x, ~30s, client times out first) stay excluded.
      # See bd my-little-flake-6goz.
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
          - id: ling-3.1-flash-free
            name: ling-3.1-flash-free
            reasoning: true
            input: [text, image]
            contextWindow: 262144
            maxTokens: 4096
          - id: mimo-v2.6-flash-free
            name: mimo-v2.6-flash-free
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
          - id: longcat-2.5-preview-free
            name: longcat-2.5-preview-free
            reasoning: true
            input: [text, image]
            contextWindow: 1000000
            maxTokens: 4096
          - id: nemotron-3-ultra-free
            name: nemotron-3-ultra-free
            reasoning: true
            input: [text, image]
            contextWindow: 1000000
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

  # User-level MCP servers (~/.omp/agent/mcp.json). MCP server *definitions*
  # live ONLY in mcp.json (project .omp/mcp.json or this user file) -- there
  # is no `mcp.servers` config.yml key, only behavior keys
  # (mcp.enableProjectConfig/notifications/renderMarkdownResults). Mirrors
  # ~/.config/mcp/mcp.json, the set pi already runs daily: mcp-nixos (nix
  # options/packages, on PATH), context7 + playwright + lemma (npx-pinned),
  # sops-mcp (public age key only -- no secret). Playwright needs a CDP
  # listener on :9222 or its tools fail at call time, not at startup.
  home.file.".omp/agent/mcp.json".text = ''
    {
      "mcpServers": {
        "mcp-nixos": {
          "command": "mcp-nixos"
        },
        "context7": {
          "command": "npx",
          "args": ["-y", "@upstash/context7-mcp@4.0.4"]
        },
        "playwright": {
          "command": "npx",
          "args": [
            "-y",
            "@playwright/mcp@0.0.82",
            "--browser",
            "chromium",
            "--cdp-endpoint",
            "http://localhost:9222"
          ]
        },
        "lemma": {
          "command": "npx",
          "args": ["-y", "lemma-mcp@0.20.0"]
        },
        "sops-mcp": {
          "command": "sops-mcp",
          "env": {
            "SOPS_MCP_AGE_PUBLIC_KEY": "age1e7cxv78jqty3v8rxv7uzerz7eef0fyqj9wafg30thm20xa8lpyaq9sr3us"
          }
        }
      }
    }
  '';
}
