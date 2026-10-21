{ lib, config, ... }:
let
  # Single source for the sops-mcp age public key (git-safe public key only).
  # Mirrored into both the MCP server env below and home.sessionVariables for
  # shell/CLI parity. SOPS_AGE_KEY (private, mutations only) must NEVER go here.
  sopsMcpAgePublicKey = "age1e7cxv78jqty3v8rxv7uzerz7eef0fyqj9wafg30thm20xa8lpyaq9sr3us";
  # Build-time JSONC overlay merge for oh-my-openagent.jsonc (Wave 3 Task 2/4).
  # Pure Nix: strip full-line // comments, builtins.fromJSON, deep-merge
  # (objects recurse, lists concat+dedup via lib.unique, scalars replace).
  # Mirrors external merge-jsonc.js semantics. No runtime jq/python json.load.
  readJsonc =
    path:
    builtins.fromJSON (
      builtins.concatStringsSep "\n" (
        builtins.filter (line: builtins.match "^[[:space:]]*//.*" line == null) (
          lib.splitString "\n" (builtins.readFile path)
        )
      )
    );
  mergeJsonc =
    a: b:
    if builtins.isAttrs a && builtins.isAttrs b then
      builtins.foldl' (
        acc: name:
        if builtins.hasAttr name acc then
          acc // { ${name} = mergeJsonc acc.${name} (builtins.getAttr name b); }
        else
          acc // { ${name} = builtins.getAttr name b; }
      ) a (builtins.attrNames b)
    else if builtins.isList a && builtins.isList b then
      lib.unique (a ++ b)
    else
      b;
  omoBase = readJsonc ./opencode/jsonc/base.jsonc;
  omoFallbacks = readJsonc ./opencode/jsonc/overlays/fallbacks.jsonc;
  omoSkills = readJsonc ./opencode/jsonc/overlays/skills.jsonc;
  omoMerged = mergeJsonc (mergeJsonc omoBase omoFallbacks) omoSkills;
  omoJsoncFile = builtins.toFile "oh-my-openagent.jsonc" (builtins.toJSON omoMerged);
in
{
  # Shell parity for the sops-mcp public key; secrets/stellar/secrets.yaml stays
  # CLI-managed (multi-recipient in .sops.yaml + no _meta_unencrypted, so sops-mcp
  # mutations are unusable — see MCP block comment below).
  home.sessionVariables.SOPS_MCP_AGE_PUBLIC_KEY = sopsMcpAgePublicKey;

  programs.opencode = {
    enable = true;
    web.enable = true;
    enableMcpIntegration = true;

    settings = {
      autoupdate = false;
      shell = "bash";
      # opencode's default and title models go through the local ip-rotator
      # proxy, not straight to opencode's zen. Measured 2026-10-10: the direct
      # provider produced 91,375 stream errors in this log, all
      # providerID=opencode (rate limits, "Model is unavailable", deprecated
      # exo-free) while the proxy served the same ids 200 -- and providerID=
      # rotator-vm appears ZERO times, i.e. opencode was never using it.
      #
      # Safe to depend on the proxy: zen_session.py:92 pins SESSION_PROVIDER to
      # the literal "opencode" and passes providerID explicitly (lines 1111,
      # 1204), so the proxy's session upstream keeps calling zen DIRECTLY by
      # name. Changing the default here cannot route the proxy back into itself.
      #
      # small_model is the title/summary model and must be an id the proxy
      # actually serves: mimo-v2.6-flash-free 403s FreeTierError through the
      # proxy (2/2), so it stays on the direct provider where it still answers.
      model = "rotator-vm/space-bunny-free";
      small_model = "opencode/mimo-v2.6-flash-free";
      provider = {
        # opencode serve :3000 is retained ONLY as the ip-rotator-proxy
        # session-fallback upstream; omp is the daily driver.
        opencode = {
          # Hardening (2026-09-15): drop encrypted-reasoning passthrough so a
          # continued/forked session can never fail with
          # "reasoning encrypted_content was not issued to this caller".
          # Cost: the model re-thinks each turn instead of resuming encrypted
          # blocks; reasoning summaries still display. Scoped per reasoning
          # model, not provider-wide, so non-reasoning models are untouched.
          models = {
            "muse-spark-1.3-contributor-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "deepseek-v4-flash-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "mimo-v2.5-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "nemotron-3-ultra-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "kimi-k2.5-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "minimax-m3-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
          };
        };
        # rotator-vm: the local ip-rotator proxy on :8000
        # (hosts/stellar/services/ip-rotator-proxy.nix). The dual-VM tunnels
        # (:18023/:18024) are dead (fleet down since 2026-09-29), so the
        # provider name stays `rotator-vm` (hermes `--provider rotator-vm` and
        # pi's registerProvider both key on it) but the endpoint is the local
        # service. hermes and pi resolve their own provider config and never
        # read this file, so the wire format here is opencode's business only.
        #
        # This provider was UNUSED until 2026-10-10 despite being configured:
        # every stream error in the opencode log carried providerID=opencode
        # and none carried providerID=rotator-vm. Two independent faults, both
        # fixed in this file:
        #   1. the default/small models named the direct provider, so nothing
        #      ever routed here (fixed above);
        #   2. npm was @ai-sdk/anthropic, which POSTs /v1/messages, where the
        #      proxy forwards the client's dummy key upstream and draws a 401
        #      for EVERY model (fixed below).
        #
        # Ids are kept in step with measured 200s on /v1/chat/completions, not
        # with GET /v1/models: an advertised id is not a promise, and a stale
        # entry costs an opaque 403 or a hang rather than a clear error.
        # bd my-little-flake-tvem, my-little-flake-65er, my-little-flake-hawe.
        #
        # Wire format and the measured-id list are documented at the provider
        # body below.
        rotator-vm = {
          # openai wire format, NOT anthropic. The proxy's /v1/messages handler
          # (server.py:3745) forwards the CLIENT's x-api-key straight upstream,
          # so a local dummy key draws an upstream 401 for every model. The
          # openai route /v1/chat/completions takes no auth at all (verified
          # 200 with and without a key) and is what omp's local-proxy has
          # always used. This is the bd my-little-flake-65er 401, re-entered
          # through a different file: omp.nix dropped its rotator-vm copy in
          # 2026-10-03, opencode.nix kept it.
          npm = "@ai-sdk/openai-compatible";
          name = "rotator-vm (local ip-rotator proxy on :8000)";
          options = {
            baseURL = "http://127.0.0.1:8000/v1";
            apiKey = "rotator-local-dummy";
          };
          # Re-measured 2026-10-10 by POST /v1/chat/completions, 3 probes each.
          # Kept ids are the ones that actually return 200; two advertised ids
          # were dropped because they do not:
          #   ling-3.1-flash-free   403 x2 FreeTierError ("free tier can only be
          #                          used from within OpenCode") -- the direct
          #                          upstream path refuses it.
          #   step-5-preview-free   advertised by /v1/models but hung 2/2 at a
          #                          30s client timeout. bd my-little-flake-hawe
          #                          already records a large-cap request wedging
          #                          this control plane for 4.5min, so an id that
          #                          hangs is not kept as "fallback".
          # An advertised id is NOT a promise (see the stale-catalogue note
          # above); only a measured 200 is.
          models = {
            "space-bunny-free" = {
              name = "space-bunny-free via rotator-vm";
              limit = {
                context = 1048576;
                # 4096 is the proven-200 ceiling; a large max_tokens hung this
                # proxy for 120s with zero bytes (bd my-little-flake-hawe).
                output = 4096;
              };
            };
            "nemotron-3-ultra-free" = {
              name = "nemotron-3-ultra-free via rotator-vm";
              limit = {
                context = 1000000;
                output = 4096;
              };
            };
            "nemotron-3.5-lightning-free" = {
              name = "nemotron-3.5-lightning-free via rotator-vm";
              limit = {
                context = 262144;
                output = 4096;
              };
            };
          };
        };
        # claude-gw: Claude (Pro/Max subscription) via the local omp
        # auth-gateway. One login, shared by every agent on the host.
        #
        # See home-manager/omp-auth-gateway.nix for the design and the
        # measured wire behaviour. Two details are load-bearing here:
        #
        #  * npm is @ai-sdk/openai-compatible, NOT @ai-sdk/anthropic.
        #    The gateway accepts ONLY `Authorization: Bearer` (an
        #    x-api-key-only request gets 401 {"error":"unauthorized"}),
        #    and @ai-sdk/anthropic sends x-api-key. The openai-compatible
        #    SDK sends Authorization: Bearer, which the gateway accepts.
        #    Verified live: opencode -> gateway -> broker -> Anthropic
        #    returned Anthropic's own 401 for a dummy token, i.e. the
        #    whole chain was exercised.
        #  * apiKey is a {file:...} reference, so the gateway bearer is
        #    read at RUNTIME from the 0600 token file. A literal here
        #    would land in the Nix store, which is world-readable.
        #
        # The model ids are NOT hardcoded: opencode has no discovery for
        # custom providers, so the list is maintained alongside the
        # gateway's served catalog. `omp-claude-models` prints the live
        # ids; refresh this block when Anthropic's roster changes.
        claude-gw = {
          npm = "@ai-sdk/openai-compatible";
          name = "Claude via local omp auth-gateway";
          options = {
            baseURL = "http://${config.programs.ompAuthGateway.gatewayBind}/v1";
            apiKey = "{file:~/${config.programs.ompAuthGateway.tokenFile}}";
          };
          models = {
            "claude-opus-4-8" = {
              name = "claude-opus-4-8 via claude-gw";
              limit = {
                context = 1000000;
                output = 128000;
              };
            };
          };
        };
      };
      plugin = [
        "@simonwjackson/opencode-direnv@2025.1211.9"
        # "@ramtinj95/opencode-tokenscope@1.8.1" # 1yc6 Phase-2 drop (audit: 0 hooks, count-only); re-add if /tokenscope needed
        "opencode-log-sanitizer@1.0.0" # strips nix build log noise
        "opencode-ignore@1.1.0"
        # "opencode-ascii@0.1.8" # disabled per user request
        # "opencode-autotitle@0.1.3" # 1yc6 Phase-2 drop (audit: message.part.updated + session.idle, hot-path per-token)
        "opencode-handoff@0.5.0" # joshuadavidthomas handoff (not andrewhampton variant)
        "opencode-session-switch@0.1.7" # session switching via sidebar dropdown
        "@spoons-and-mirrors/subtask2@0.3.5" # PolyForm Noncommercial license
        "opencode-plan-manager@1.1.11"
        "opencode-beads@0.8.0"
        "opentmux@1.5.7" # tmux integration; see eval/13-opentmux.json
        # Full harness (upgrade from slim; MUST NOT co-install slim — duplicate agents/hooks).
        # Keep OMO team_mode off (default); Mission Control is the autopilot vehicle.
        "oh-my-openagent@4.19.4"
        # Fleet dispatcher: tmux worktrees + DAG plans + autopilot/supervisor + merge-train.
        # Keep defaultPlacement "session" (MC side) so it doesn't fight opentmux windows.
        "opencode-mission-control@1.6.0"
        "opencode-agents-sidebar@1.0.8" # TUI sidebar showing all agents grouped by category
        "opencode-froggy@0.12.0" # hooks + specialized agents (architect, doc-writer, rubber-duck, partner, code-reviewer)
        "opencode-agent-skills@0.7.0" # JDT dynamic skills loader (same author as beads/handoff already in use)
        "opencode-workaholic@0.4.0" # on-demand min-duration timer via /workaholic (checkout-gated, idle until invoked)
        "envsitter-guard@0.0.4" # blocks agents from reading/editing .env* (safe inspection via fingerprints only)
        [
          "@devtheops/opencode-plugin-otel"
          {
            enabled = true;
            endpoint = "http://localhost:8428";
            protocol = "http/protobuf";
            metricsInterval = 60000;
            resourceAttributes = "service.name=opencode,host.name=stellar";
          }
        ]
      ];
      plugins.subtask2.replace_generic = true;
      mcp = {
        mcp-nixos = {
          type = "local";
          command = [ "mcp-nixos" ];
          enabled = true;
        };
        # Context7 MCP for documentation retrieval (was excluded by oh-my-opencode-slim orchestrator)
        context7 = {
          type = "local";
          command = [
            "npx"
            "-y"
            "@upstash/context7-mcp@4.0.4"
          ];
          enabled = true;
        };
        # Grafana MCP for dashboards, metrics, logs, alerting
        grafana = {
          type = "local";
          command = [
            "uvx"
            "mcp-grafana"
          ];
          enabled = true;
          environment = {
            GRAFANA_URL = "http://localhost:2345";
            # Token intentionally NOT stored here (was plaintext, beads P0 my-little-flake-4d1).
            # Export GRAFANA_SERVICE_ACCOUNT_TOKEN in your shell; opencode interpolates {env:...} at runtime.
            GRAFANA_SERVICE_ACCOUNT_TOKEN = "{env:GRAFANA_SERVICE_ACCOUNT_TOKEN}";
          };
        };
        # Postgres MCP for read-only database inspection (schema resources + query tool).
        # No postgresql server runs on stellar today (postgresql/authelia both
        # disabled), so the URL comes from the environment at runtime — same
        # {env:...} pattern as the grafana token above, nothing secret in the
        # store. Upstream takes the URL as a CLI arg; opencode interpolates
        # {env:...} there too. Example:
        #   export POSTGRES_URL="postgresql://odoo@/run/postgresql/odoo?host=/run/postgresql"
        # (peer-auth socket URL, no password) or a TCP URL for a remote host.
        postgres = {
          type = "local";
          command = [
            "npx"
            "-y"
            "@modelcontextprotocol/server-postgres@0.6.2"
            "{env:POSTGRES_URL}"
          ];
          enabled = true;
        };
        # sops-mcp: agents manage SOPS-encrypted secrets without plaintext crossing the MCP boundary.
        # v1 single-recipient only (.sops.yaml multi-recipient stays CLI-managed, beads bre).
        # secrets/stellar/secrets.yaml is multi-recipient with no _meta_unencrypted:
        # list (key names + metadata) via MCP is fine, all mutations via sops CLI
        # with shell-memory-only plaintext (never in tool params/logs).
        # Public key is git-safe. SOPS_AGE_KEY (private, mutations only) must NEVER go here —
        # export it in the opencode process env only if rotate/add tools are needed.
        sops-mcp = {
          type = "local";
          command = [ "sops-mcp" ];
          enabled = true;
          environment = {
            SOPS_MCP_AGE_PUBLIC_KEY = sopsMcpAgePublicKey;
          };
        };
        # lemma: persistent cross-session memory (MCP server lemma-mcp, MIT).
        # Skill text lives at /home/inti/.agents/skills/lemma (outside the repo,
        # symlinked by its own updater, never redeployed here.
        # State (~/.lemma/lemma.db) is persisted via home-manager/persist.nix.
        lemma = {
          type = "local";
          command = [
            "npx"
            "-y"
            "lemma-mcp@0.20.0"
          ];
          enabled = true;
        };
        # Playwright MCP for browser verification (visual-qa skill).
        # Trialed 2026-09-19 via /tmp/eval: 25 browser_* tools, now wired to
        # Nix-provided chromium via CDP (my-little-flake-lml6). The headless
        # chromium-cdp user service (home-manager/desktop/chromium.nix) exposes
        # http://localhost:9222; MCP connects with --cdp-endpoint, so no root
        # browser install is needed and Brave remains the user browser.
        playwright = {
          type = "local";
          command = [
            "npx"
            "-y"
            "@playwright/mcp@0.0.82"
            "--browser"
            "chromium"
            "--cdp-endpoint"
            "http://localhost:9222"
          ];
          enabled = true;
        };
      };
    };
    web.extraArgs = [
      "--port"
      "3000"
      "--hostname"
      "127.0.0.1"
    ];
    # Serve-process env for the coding tool (rg76): sops-rendered EnvironmentFile
    # (KEY=VALUE). Supplies EXA_API_KEY to :3000 agents; TUI gets it from shell
    # envExtra instead. Nothing secret in the store — just the file path.
    web.environmentFile = "/run/secrets/opencode-web-env";

    # Skill deploys were removed here (2026-10-10). omp is the daily driver and
    # owns skills; they now live in home-manager/skills.nix, targeting
    # ~/.agents/skills/ (omp reads that path natively). opencode retains no
    # skills.* assignments and no xdg.configFile."opencode/skills" entries.
  };

  xdg.configFile."opencode/plugins/worktree/worktree.ts" = {
    source = ./opencode-plugins/worktree/worktree.ts;
  };
  xdg.configFile."opencode/plugins/worktree/kdco-primitives" = {
    source = ./opencode-plugins/worktree/kdco-primitives;
    recursive = true;
  };
  xdg.configFile."opencode/plugins/worktree/worktree" = {
    source = ./opencode-plugins/worktree/worktree;
    recursive = true;
  };
  # NOTE: opencode reads ~/.config/opencode/package.json with strict JSON parsing,
  # so ./opencode-plugins/package.json must stay comment-free (no // comments).
  # Keep its dependencies synced with settings.plugin above (same names + versions).
  xdg.configFile."opencode/package.json" = {
    source = ./opencode-plugins/package.json;
  };
  xdg.configFile."opencode/command/tokenscope.md" = {
    source = ./opencode/command/tokenscope.md;
  };
  xdg.configFile."opencode/command/spec.md" = {
    source = ./opencode/command/spec.md;
  };
  xdg.configFile."opencode/command/review-security.md" = {
    source = ./opencode/command/review-security.md;
  };
  # oh-my-openagent role-model map (my-little-flake-xxe; roles migrated from
  # the retired slim config, removed 2026-09-19 — oh-my-openagent@4.19.4
  # discovery never loaded the slim filename, so the models live here).
  xdg.configFile."opencode/oh-my-openagent.jsonc" = {
    source = omoJsoncFile;
  };
  xdg.configFile."opencode/eval" = {
    source = ./opencode/eval;
    recursive = true;
  };
  xdg.configFile."opencode/session-number-switch.js" = {
    source = ./opencode/session-number-switch.js;
  };
  xdg.configFile."opencode/subtask2.jsonc" = {
    source = ./opencode/subtask2.jsonc;
  };
}
