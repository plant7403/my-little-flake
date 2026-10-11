# Agent skills for stellar -- omp-native deployment.
#
# These land in ~/.agents/skills/<name>/SKILL.md (home-relative via home.file,
# NOT xdg.configFile and NOT xdg.dataFile). omp is the daily driver and scans
# ~/.agents/skills natively (skills.enableAgentsUser defaults true, verified in
# the 18.2.7 binary's loadSkills() default set), so this path needs no omp
# bridge key: programs.omp.settings.skills.customDirectories was removed on
# this cutover (2026-10-11) along with the opencode skill deploys.
#
# Why home-relative and not XDG: ~/.config/agents/skills is NOT on omp's scan
# path; only the bare ~/.agents dir is. xdg.configFile would have produced a
# dead tree.
#
# Owns every skill deploy on this host (beads my-little-flake-rj0n: the
# workflow-audit rule "every deployed skill dir traces to exactly one repo
# source" -- this module is that single trace point). Sibling module
# opencode.nix / opencode-orphans.nix no longer ship any skill.
#
# NOT deployed here, deliberately:
#   lemma            -- real dir at ~/.agents/skills/lemma, owned by its own
#                       updater (home.activation.lemmaSkill in opencode.nix
#                       points opencode AT it). Clobbering it would break it.
#   terminal-browser -- symlink into ~/.local/share/terminal-browser, managed
#                       by that tool's installer.
#
# Supporting files ship INSIDE the same skill dir so the relative
# [references/*.md] / scripts/*.mjs links inside each SKILL.md resolve. Directory
# sources use home.file's default (symlink to the store dir) rather than
# `recursive = true`: one link instead of 44, same read path.
{
  ...
}:

{
  # ---------------------------------------------------------------------------
  # nixos -- inline body, verbatim from home-manager/opencode.nix (skills.nixos,
  # harvested 2026-10-11). ~165 lines of curated nixpkgs/nix.dev search guidance
  # and the stellar-stack routing table: NEVER retype or summarise it. Edit the
  # prose above with care or not at all.
  #
  # The closing '' sits at the SAME 6-space indent as the body on purpose:
  # Nix strips exactly that much, so the rendered SKILL.md is byte-identical to
  # ~/.config/opencode/skills/nixos/SKILL.md (verified by diff before the
  # cutover). Re-indenting the body without moving the closer would prepend two
  # spaces to all 165 lines.
  # ---------------------------------------------------------------------------
  home.file.".agents/skills/nixos/SKILL.md".text = ''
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

  # nixos references: the tables above link [references/<name>.md], so they must
  # sit next to SKILL.md. Source dir is ./opencode/nixos-skill/references
  # (44 files). Live-deploy recipe for CHECKLIST.md item 7 is mirrored inline
  # in the "Live-deploy verify (stellar)" section of the body above.
  home.file.".agents/skills/nixos/references".source = ./opencode/nixos-skill/references;

  # ---------------------------------------------------------------------------
  # Single-file skills. Bodies live in the repo (not inline) so SKILL.md and any
  # sidecar stay in sync. Every comment below was carried over verbatim from the
  # opencode.nix / opencode-orphans.nix deploys being removed on this cutover.
  # ---------------------------------------------------------------------------

  # workflow-audit: recurring read-only health audit skill (weekly / on-demand).
  # Body lives in a file (not inline) so SKILL.md + CHECKLIST.md stay in sync;
  # mirrors the skills.nixos pattern, ships to skills/workflow-audit/SKILL.md.
  # Explicitly NOT a systemd timer (owner choice: skill, not timer).
  home.file.".agents/skills/workflow-audit/SKILL.md".source = ./opencode/workflow-audit/SKILL.md;
  # Live-deploy recipe lives in CHECKLIST.md item 7 (Done/store-path,
  # readlink booted-vs-current, which/symlinks, 7-day err, jsonc rg rule,
  # stale-unit vs store ExecStart truth) -- mirrored in skills.nixos above.
  home.file.".agents/skills/workflow-audit/CHECKLIST.md".source =
    ./opencode/workflow-audit/CHECKLIST.md;

  # auto-resolve: autonomy-first solver (assume defaults, zero mid-work
  # questions, hard safety stops only). Overlays command/spec.md, never edits it.
  home.file.".agents/skills/auto-resolve/SKILL.md".source = ./opencode/auto-resolve/SKILL.md;

  # skill-forge: dynamic skill/agent/command scaffolder + auto-wirer.
  home.file.".agents/skills/skill-forge/SKILL.md".source = ./opencode/skill-forge/SKILL.md;

  # build-with-exa: Exa API canonical usage (vendored snapshot v0.2.0 from
  # exa-labs/agent-skills via `npx skills add`, rg76). Never edit the vendored
  # copy -- re-run skills add + re-vendor to update. References ship below.
  # Default surface for nixos-config research: /search, query +
  # type:auto + contents:{highlights:true}; every other field is gated
  # (see SKILL.md + references/). Auth: EXA_API_KEY (shell envExtra for TUI,
  # web.environmentFile for serve).
  home.file.".agents/skills/build-with-exa/SKILL.md".source = ./opencode/build-with-exa/SKILL.md;
  # build-with-exa supporting files: SKILL.md resolves [references/*.md] relative
  # to its skill dir, so ship them alongside (mirrors skills/nixos pattern above).
  home.file.".agents/skills/build-with-exa/references".source = ./opencode/build-with-exa/references;

  # omp-reflect: learning loop for omp work (sessions + .omo/bd/lemma ->
  # smallest useful asset). Ships to the omp-native ~/.agents/skills directly;
  # omp picks it up as /skill:omp-reflect (enableSkillCommands=true default),
  # zero-copy, no bridge key.
  home.file.".agents/skills/omp-reflect/SKILL.md".source = ./opencode/omp-reflect/SKILL.md;

  # ---------------------------------------------------------------------------
  # Orphan skills vendored into the repo (beads: my-little-flake-rj0n).
  #
  # These 7 skills lived only under ~/.config/opencode/skills/ (Aug-31 vintage,
  # no repo source) while the workflow-audit requires every skill to trace to
  # exactly one repo file. Bodies are byte-identical copies of the live dirs;
  # never edit the vendored copies to fix drift -- re-copy from live after an
  # owner-side skill update, then rebuild.
  #
  # Sidecars that resolve relative to their skill dir ship beside SKILL.md
  # (mirrors the build-with-exa/references pattern above).
  # ---------------------------------------------------------------------------
  home.file.".agents/skills/clonedeps/SKILL.md".source = ./opencode/clonedeps/SKILL.md;
  home.file.".agents/skills/clonedeps/codemap.md".source = ./opencode/clonedeps/codemap.md;
  home.file.".agents/skills/clonedeps/README.md".source = ./opencode/clonedeps/README.md;

  home.file.".agents/skills/codemap/SKILL.md".source = ./opencode/codemap/SKILL.md;
  home.file.".agents/skills/codemap/codemap.md".source = ./opencode/codemap/codemap.md;
  home.file.".agents/skills/codemap/README.md".source = ./opencode/codemap/README.md;
  # codemap scripts dir ships beside SKILL.md: the walkthrough's Step 2/3/4
  # commands invoke codemap.mjs by absolute path. KNOWN DRIFT to report to the
  # integrator: the vendored SKILL.md still hardcodes
  # ~/.config/opencode/skills/codemap/scripts/codemap.mjs (lines 43/60/74) --
  # the OLD bridge path. After the bridge removal those commands are dead
  # until the SKILL.md body is re-pointed at ~/.agents/skills/...; vendored
  # copies are never edited here (beads my-little-flake-rj0n rule).
  home.file.".agents/skills/codemap/scripts".source = ./opencode/codemap/scripts;

  home.file.".agents/skills/deepwork/SKILL.md".source = ./opencode/deepwork/SKILL.md;

  home.file.".agents/skills/reflect/SKILL.md".source = ./opencode/reflect/SKILL.md;

  home.file.".agents/skills/simplify/SKILL.md".source = ./opencode/simplify/SKILL.md;
  home.file.".agents/skills/simplify/codemap.md".source = ./opencode/simplify/codemap.md;
  home.file.".agents/skills/simplify/README.md".source = ./opencode/simplify/README.md;

  home.file.".agents/skills/verification-planning/SKILL.md".source =
    ./opencode/verification-planning/SKILL.md;

  home.file.".agents/skills/worktrees/SKILL.md".source = ./opencode/worktrees/SKILL.md;

  # opencode-pentester -- vendored under home-manager/skills-src for rebuild
  # survival: it was live only in ~/.config/opencode/skills/ with no Nix source
  # (delivered at runtime by the opencode-agent-skills plugin), so any
  # repo-driven activation of this module would silently drop it.
  home.file.".agents/skills/opencode-pentester/SKILL.md".source =
    ./skills-src/opencode-pentester/SKILL.md;
  home.file.".agents/skills/opencode-pentester/db".source = ./skills-src/opencode-pentester/db;
  home.file.".agents/skills/opencode-pentester/playbooks".source =
    ./skills-src/opencode-pentester/playbooks;
  home.file.".agents/skills/opencode-pentester/templates".source =
    ./skills-src/opencode-pentester/templates;
}
