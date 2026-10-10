{ lib, ... }:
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
      instructions = [
        "https://raw.githubusercontent.com/JRedeker/opencode-shell-strategy/trunk/shell_strategy.md"
        ./opencode/instructions/karpathy-prompt.md
        ./opencode/instructions/must-never.md
      ];
      # Both ids below were verified against the live proxy catalogue
      # (GET 127.0.0.1:8000/v1/models, 2026-10-07): neither deepseek-v4-flash-free
      # nor mimo-v2.5-free is advertised any more, and an unadvertised id draws a
      # 502 from the proxy. Keep these in step with the served catalogue, not with
      # the last one that worked.
      model = "opencode/space-bunny-free";
      small_model = "opencode/mimo-v2.6-flash-free";
      # Nix LSP: nixd (built-in opencode entry for .nix; already on PATH via
      # profile). Gives the agent diagnostics on .nix edits. `lsp` is disabled
      # by default, so an explicit block is required. nixd is preferred over
      # nil here because it is opencode's built-in .nix server.
      lsp = {
        nixd = {
          command = [ "nixd" ];
          initialization = {
            nixd = {
              nixpkgs = {
                expr = "import <nixpkgs> { }";
              };
              formatting = {
                command = [ "nixfmt" ];
              };
              options = {
                nixos = {
                  expr = "(builtins.getFlake \"/home/inti/my-little-flake\").nixosConfigurations.stellar.options";
                };
                home-manager = {
                  expr = "(builtins.getFlake \"/home/inti/my-little-flake\").nixosConfigurations.stellar.options.home-manager.users.type.getSubOptions []";
                };
              };
            };
          };
        };
      };
      provider = {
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
        # rotator-vm: local ip-rotator proxy on :8000 (proxy-only, no
        # rotation; hosts/stellar/services/ip-rotator-proxy.nix). The dual-VM
        # tunnels (:18023/:18024) are dead (fleet down since 2026-09-29), so
        # the provider name stays `rotator-vm` (hermes `--provider rotator-vm`
        # depends on it) but the endpoint is the local service now.
        # These ids are advertised again because the proxy now re-serves Zen
        # free-tier refusals through a local opencode session (zen_session.py in
        # the vendored proxy source). The 403 that made them unusable was a
        # verdict on the direct HTTP route, not on the models.
        #
        # Keep this list in step with the proxy's /v1/models: an id advertised
        # there is a promise backed by a real 200 probe, and a stale entry costs
        # an opaque 403 rather than a clear error.
        # Re-measured 2026-10-08 by POST /v1/messages, not by /v1/models. EVERY
        # advertised id except space-bunny-free is session-backed -- the proxy
        # itself logs "not served directly but is reachable via session
        # upstream" for all of them, including longcat-2.5-preview-free and
        # nemotron-3.5-lightning-free. Only space-bunny-free answers on the
        # direct path. It returns an empty body to the bare prompt "PONG" but
        # real text plus usage output_tokens with "reply with PONG" at
        # max_tokens 8 AND 32 (measured 2026-10-08), so the body is
        # prompt-dependent, not a dead provider -- and still not asserted, to
        # keep the signal on route liveness.
        # That fallback served 19 requests against 294 failures over 24h, so
        # every id here is reachable but NOT dependable. The earlier "the
        # remaining three all returned 200" was measured on a healthier day
        # (2026-10-07). Keep all three regardless: they are the only route to
        # those models, and dropping a partially-available id would remove the
        # failover the pool exists to provide.
        # bd my-little-flake-tvem.
        rotator-vm = {
          npm = "@ai-sdk/anthropic";
          name = "rotator-vm (local rotator proxy, text-only fallback)";
          options = {
            baseURL = "http://127.0.0.1:8000/v1";
            apiKey = "rotator-local-dummy";
          };
          models = {
            "space-bunny-free" = {
              name = "space-bunny-free via rotator-vm";
            };
            "muse-spark-1.3-contributor-free" = {
              name = "muse-spark-1.3-contributor-free via rotator-vm";
            };
            "nemotron-3-ultra-free" = {
              name = "nemotron-3-ultra-free via rotator-vm";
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
        # symlinked in by home.activation.lemmaSkill below so its own updater keeps working).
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
    tui = {
      theme = lib.mkForce "system";
      keybinds = {
        command_list = "ctrl+alt+p";
      };
      plugin = [
        "./herdr-tui-session.js"
        "./session-number-switch.js"
      ];
      # Desktop notifications + attention sounds: explicitly off. The docs
      # default (attention.enabled = false) already covers this, but stating it
      # keeps the intent declarative if a future default flips. NOT a
      # replacement for removing the notifier plugin above — that one pings
      # dbus directly and ignores TUI config entirely.
      attention = {
        enabled = false;
        notifications = false;
        sound = false;
      };
    };

    skills.nixos = ''
      ---
      name: nixos
      description: Use when the user asks about NixOS, Nix language, flakes, nixpkgs, configuration.nix, nixos-rebuild, modules, options, overlays, derivations, mkDerivation, callPackage, home-manager, nix-darwin, devenv, packaging, cross-compilation, binary caches, garbage collection, NixOS containers, networking, firewall, systemd services, filesystems, LUKS, Wayland, X11, kernel, profiles, NixOS testing or VM tests, ISO images, Docker images, Raspberry Pi, Terraform, distributed builds, remote machines, pinning nixpkgs, rollback, generations, Nix Pills, niri, noctalia, stylix, lanzaboote, disko, sops-nix, impermanence, nvf, direnv-instant, chaotic-nyx, passless, victoriametrics, victorialogs, or any topic related to configuring, packaging, deploying, or troubleshooting NixOS and the Nix ecosystem.
      version: 0.3.0
      ---

      # NixOS Documentation

      Complete reference for NixOS and the Nix ecosystem, auto-generated from official repositories:

      - [nix.dev](https://nix.dev/) — tutorials, guides, best practices
      - [NixOS Manual](https://nixos.org/manual/nixos/stable/) — from `NixOS/nixpkgs`
      - [Nix Pills](https://nixos.org/guides/nix-pills/) — progressive learning series
      - [Release Wiki](https://nixos.github.io/release-wiki/) — NixOS release process

      The `references/` directory contains full, unmodified documentation from those sources, updated daily.

      ## How to Use

      1. Identify the topic from the user's question and read the matching reference file from the tables below.
      2. Base answers on those files. If more detail is needed, fetch the latest docs from the raw GitHub URLs in Live Fetching.
      3. Distinguish between **NixOS module options** (`services.nginx.enable = true;`) and **Nix language expressions** (`pkgs.mkDerivation { ... }`).
      4. Show examples using current syntax (`configuration.nix` or flake-based configs). When flakes are relevant, show both the classic (channels) and flakes approach.
      5. For packaging, prefer the `callPackage` pattern over raw `import`.
      6. Beginners: start with `references/first-steps.md` or `references/nix-pills.md`. Troubleshooting: check `references/troubleshooting.md` and `references/faq.md` first. System issues: `references/nixos-administration.md`.

      ## Reference Files

      ### Getting Started

      | Topic | File |
      |-------|------|
      | Installing Nix package manager | **`references/install-nix.md`** |
      | NixOS installation (USB, PXE, VirtualBox, proxy, other distro) | **`references/nixos-installation.md`** |
      | First steps (ad-hoc shells, declarative shell, reproducible scripts) | **`references/first-steps.md`** |
      | Upgrading NixOS | **`references/nixos-upgrading.md`** |
      | Changing NixOS configuration | **`references/nixos-changing-config.md`** |
      | Glossary and terminology | **`references/glossary.md`** |
      | FAQ | **`references/faq.md`** |

      ### Nix Language & Concepts

      | Topic | File |
      |-------|------|
      | Nix language tutorial | **`references/nix-language.md`** |
      | Flakes (concept and usage) | **`references/flakes.md`** |
      | callPackage design pattern | **`references/callpackage.md`** |
      | Module system (basics and deep dive) | **`references/module-system.md`** |
      | Working with local files in Nix | **`references/working-with-local-files.md`** |
      | Pinning nixpkgs versions | **`references/pinning-nixpkgs.md`** |
      | Nix Pills (progressive learning, 20 lessons) | **`references/nix-pills.md`** |

      ### NixOS Configuration

      | Topic | File |
      |-------|------|
      | Configuration syntax, modularity, abstractions | **`references/nixos-config-syntax.md`** |
      | Package management (declarative, ad-hoc, custom packages) | **`references/nixos-package-mgmt.md`** |
      | User management | **`references/nixos-user-mgmt.md`** |
      | Networking (firewall, SSH, IPv4/6, wireless, NetworkManager) | **`references/nixos-networking.md`** |
      | Filesystems (LUKS, SSHFS, OverlayFS) | **`references/nixos-filesystems.md`** |
      | Display server (X11, Wayland, Xfce, GPU acceleration) | **`references/nixos-display-server.md`** |
      | Linux kernel configuration | **`references/nixos-linux-kernel.md`** |
      | Kubernetes | **`references/nixos-kubernetes.md`** |
      | Configuration profiles (minimal, graphical, headless, etc.) | **`references/nixos-profiles.md`** |

      ### NixOS Administration

      | Topic | File |
      |-------|------|
      | Service management, logging, rollback, troubleshooting, boot problems | **`references/nixos-administration.md`** |
      | Containers (declarative, imperative, networking) | **`references/nixos-containers.md`** |

      ### NixOS Development

      | Topic | File |
      |-------|------|
      | Writing NixOS modules (options, types, assertions) | **`references/nixos-writing-modules.md`** |
      | NixOS tests (writing, running, interactive) | **`references/nixos-testing.md`** |
      | Building NixOS images (ISO, systemd-repart) | **`references/nixos-building-images.md`** |

      ### Packaging & Build

      | Topic | File |
      |-------|------|
      | Packaging existing software for nixpkgs | **`references/packaging-tutorial.md`** |
      | Cross-compilation | **`references/cross-compilation.md`** |

      ### Tutorials

      | Topic | File |
      |-------|------|
      | NixOS configuration on a VM | **`references/nixos-vm-tutorial.md`** |
      | Building and running Docker images | **`references/nixos-docker-tutorial.md`** |
      | Building a bootable ISO image | **`references/nixos-iso-tutorial.md`** |
      | Integration testing with VMs | **`references/nixos-testing-tutorial.md`** |
      | Deploying NixOS with Terraform | **`references/nixos-terraform-tutorial.md`** |
      | Distributed builds setup | **`references/nixos-distributed-builds.md`** |
      | NixOS on Raspberry Pi | **`references/nixos-raspberry-pi.md`** |
      | Provisioning remote machines | **`references/nixos-remote-machines.md`** |
      | Binary cache setup | **`references/nixos-binary-cache.md`** |

      ### Guides & Recipes

      | Topic | File |
      |-------|------|
      | Best practices | **`references/best-practices.md`** |
      | Troubleshooting | **`references/troubleshooting.md`** |
      | Recipes (direnv, CI, dependencies, Python env, binary cache, sharing deps) | **`references/recipes.md`** |

      ### Release Process

      | Topic | File |
      |-------|------|
      | NixOS release process, roles, branch-off, beta, freeze | **`references/release-process.md`** |

      ### This Host Stack (stellar)

      This repo is a NixOS flake for host `stellar` (x86_64-linux, user `inti`).
      For anything in this stack, read **`references/stellar-stack.md`** first —
      it routes each flake input, service, program, package, and overlay directly
      to its canonical docs + exact option path + local file ref:

      | Question about | Go directly to |
      |-------|------|
      | Any flake input (stylix, lanzaboote, disko, sops-nix, niri, noctalia, nvf, chaotic-nyx, crane, …) | stellar-stack.md "Flake inputs → docs" |
      | Any NixOS service on stellar (nginx/authelia, tailscale, grafana/VictoriaMetrics/Logs, passless, fprintd, …) | stellar-stack.md "NixOS services on stellar" |
      | Any Home-Manager program/service (ghostty, niri, direnv, firefox, zed, …) | stellar-stack.md "Home-Manager programs/services" |
      | Any custom package or overlay (`pkgs/*`, `overlays/*`) | stellar-stack.md "Custom packages" |
      | The opencode setup itself (this skill's delivery, plugins, MCPs) | stellar-stack.md "Opencode wiring" |
      | Repo rules (rebuild, persist, hashes, xontrib template) | `AGENTS.md` at repo root |

      ### Live-deploy verify (stellar)

      After any rebuild, prove the switch landed (full recipe in
      `home-manager/opencode/workflow-audit/CHECKLIST.md` item 7):
      journal `Done. The new configuration is /nix/store/...` names the
      deployed generation; `readlink /run/current-system` must match it
      (booted may lag until reboot); `which` + `ls -la` spot-check binaries
      under `/run/current-system/sw/bin`. Triage
      `journalctl -u nixos-rebuild-agent --since '7 days ago' -p err`.
      jsonc rule: inspect `*.jsonc` with `rg`, never `python json.load`
      (comments break the stdlib parser). Stale-unit truth:
      `systemctl cat` can show a stale loaded unit right after a switch —
      the nix-store `ExecStart` path (see `modules/nixos/passless.nix`)
      is the source of truth.

      ## Live Fetching

      When reference files are insufficient, fetch the latest docs from raw GitHub:

      ### nix.dev
      ```
      https://raw.githubusercontent.com/NixOS/nix.dev/master/source/<path>.md
      ```

      ### NixOS Manual (nixpkgs)
      ```
      https://raw.githubusercontent.com/NixOS/nixpkgs/master/nixos/doc/manual/<section>/<file>.md
      ```

      ### Nix Pills
      ```
      https://raw.githubusercontent.com/NixOS/nix-pills/master/pills/<NN>-<slug>.md
      ```
    '';

    # workflow-audit: recurring read-only health audit skill (weekly / on-demand).
    # Body lives in a file (not inline) so SKILL.md + CHECKLIST.md stay in sync;
    # mirrors the skills.nixos pattern, ships to skills/workflow-audit/SKILL.md.
    # Explicitly NOT a systemd timer (owner choice: skill, not timer).
    skills.workflow-audit = builtins.readFile ./opencode/workflow-audit/SKILL.md;

    # auto-resolve: autonomy-first solver (assume defaults, zero mid-work
    # questions, hard safety stops only). Overlays command/spec.md, never edits it.
    skills.auto-resolve = builtins.readFile ./opencode/auto-resolve/SKILL.md;

    # skill-forge: dynamic skill/agent/command scaffolder + auto-wirer.
    skills.skill-forge = builtins.readFile ./opencode/skill-forge/SKILL.md;

    # build-with-exa: Exa API canonical usage (vendored snapshot v0.2.0 from
    # exa-labs/agent-skills via `npx skills add`, rg76). Never edit the vendored
    # copy — re-run skills add + re-vendor to update. References ship below.
    # Default surface for nixos-config research: /search, query +
    # type:auto + contents:{highlights:true}; every other field is gated
    # (see SKILL.md + references/). Auth: EXA_API_KEY (shell envExtra for TUI,
    # web.environmentFile for serve).
    skills.build-with-exa = builtins.readFile ./opencode/build-with-exa/SKILL.md;

    # omp-reflect: learning loop for omp work (sessions + .omo/bd/lemma →
    # smallest useful asset). Ships to opencode skills; omp picks it up via
    # the skills.customDirectories bridge as /skill:omp-reflect (zero-copy).
    skills.omp-reflect = builtins.readFile ./opencode/omp-reflect/SKILL.md;
  };

  xdg.configFile."opencode/skills/nixos/references" = {
    source = ./opencode/nixos-skill/references;
    recursive = true;
  };
  # Live-deploy recipe lives in CHECKLIST.md item 7 (Done/store-path,
  # readlink booted-vs-current, which/symlinks, 7-day err, jsonc rg rule,
  # stale-unit vs store ExecStart truth) — mirrored in skills.nixos above.
  xdg.configFile."opencode/skills/workflow-audit/CHECKLIST.md" = {
    source = ./opencode/workflow-audit/CHECKLIST.md;
  };
  # build-with-exa supporting files: SKILL.md resolves [references/*.md] relative
  # to its skill dir, so ship them alongside (mirrors skills/nixos pattern above).
  xdg.configFile."opencode/skills/build-with-exa/references" = {
    source = ./opencode/build-with-exa/references;
    recursive = true;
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
  # lemma skill: source lives outside the repo (/home/inti/.agents/skills/lemma,
  # owned by its own updater), so link it at activation time instead of via the
  # store. Idempotent; writes through the .config/opencode bind mount like the
  # other managed symlinks.
  home.activation.lemmaSkill = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -e "$HOME/.config/opencode/skills/lemma" ]; then
      $DRY_RUN_CMD ln -s "/home/inti/.agents/skills/lemma" "$HOME/.config/opencode/skills/lemma"
    fi
  '';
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
