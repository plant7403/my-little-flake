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
      # Default and title models stay on the DIRECT zen provider (`opencode`),
      # never on the local ip-rotator proxy. Reversed 2026-10-23 on owner
      # instruction ("make it use direct ones always"); see bd
      # my-little-flake-mboc.
      #
      # The 2026-10-10 note that routed this through rotator-vm is obsolete:
      # the proxy's only remaining job is the ip-rotator-proxy session
      # fallback, and zen_session.py pins SESSION_PROVIDER to the literal
      # "opencode", so nothing here can route the proxy back into itself.
      #
      # Ids are measured with `opencode run --model <p/m> "Reply with exactly:
      # PONG"` (raw curl to zen 403s FreeTierError outside opencode; auth.json
      # is empty). PONG on 2026-10-23: deepseek-v4.1-flash-free,
      # mimo-v2.6-flash-free, nemotron-3.5-super-vl-free,
      # nemotron-3.5-lightning-free, nemotron-3-ultra-free, big-pickle.
      # No PONG (stream opens, zero text): glm-5.3-flash-free,
      # flint-40b-free, beam-free. Re-measure before re-pinning: the free
      # catalogue churns within hours.
      model = "opencode/deepseek-v4.1-flash-free";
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
            "deepseek-v4.1-flash-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "mimo-v2.6-flash-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "nemotron-3.5-super-vl-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "nemotron-3.5-lightning-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "nemotron-3-ultra-free".options = {
              reasoningSummary = null;
              include = [ ];
            };
            "big-pickle".options = {
              reasoningSummary = null;
              include = [ ];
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
