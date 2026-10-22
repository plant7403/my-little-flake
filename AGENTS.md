# Agent Context

## Agent Harnesses

- **omp (oh-my-positron) is the daily driver.** Interactive sessions — and this file's actual audience.
  - Config: `home-manager/omp.nix`. Session transcripts: `~/.omp/agent/sessions/<project-slug>/<ISO-UTC>_<uuid>.jsonl`.
  - Session todo: the native `todo` tool (`todo.eager=always`, `todo.remindersMax=5`) — **session-scoped**; see the split in "Issue Tracking with bd" below.
  - Plans: native `plan.autosave`, landing under `.omp/plans/`.
  - Memory: native `recall` / `reflect` (backend `mnemopi`, DB `~/.omp/agent/agent.db`) **plus** the lemma MCP (`~/.lemma/lemma.db`) — complementary, both in use.
  - Skills: `~/.agents/skills/`, plus omp's native managed skills in `~/.omp/agent/managed-skills`.
  - Worktrees: native (`worktree.base`).
  - Also native: `github`, `ast_grep`, `find`, `lsp`, `browser`, and `hub`/`task` delegation.
- **opencode is NOT gone — it is the headless daemon, and it must stay.** `opencode serve --port 3000` is the session-fallback upstream that `ip-rotator-proxy.service` depends on (`OPENCODE_SESSION_BASE=http://127.0.0.1:3000`, `SESSION_UPSTREAM_ENABLED=1`).
  - **NEVER stop, disable, uninstall, or remove that daemon.** Doing so breaks proxy session fallback.
- **bd (beads) is not omp-native.** The beads plugin was an opencode plugin; under omp there is no beads plugin, so `bd prime` is **not** auto-injected — invoke `bd` explicitly when you want it.
- **Stale opencode-plugin continuity state is archived and must be ignored.** Old plan/evidence/ledger/notepad trees moved to the archive and are not read by anything anymore; omp's live continuity is `.omp/plans/` for plans and `.omp/evidence/<plan>/` for degraded/blocked notes, plus its own memory/worktree stores.

## Repository Layout
NixOS flake for the `stellar` host (x86_64-linux). Single user `inti`. Xonsh is the primary shell.

- `flake.nix` — entry point; flake uses `nixos-unstable`. `formatter` covers all systems via `forAllSystems` (`nix fmt` / `nixfmt-tree .`).
- `hosts/stellar/` — host config + `common/` shared host config. `stellar` is the only active host.
- `modules/nixos/` & `modules/home-manager/` — reusable modules, each registered in its `default.nix`; auto-imported via `outputs.nixosModules` / `outputs.homeManagerModules`.
- `home-manager/` — user config. Which file is used is selected by `modules.frameworks.homeManager.variant` (currently `"stellar.nix"`, which imports `home.nix`) in `modules/nixos/system/frameworks.nix`.
- `pkgs/` — custom packages, wired via `pkgs/default.nix` + `overlays/additions` (`import ../pkgs final.pkgs`). Build any with `nix build .#<name>`.
- `overlays/` — `additions`, `modifications`, `unstable-packages` (exposes `pkgs.unstablePkgs`).
- `secrets/` and `home-manager/secrets/<host>/` — sops-encrypted YAML, tracked in git (NOT gitignored; key names are visible metadata, values stay encrypted — see `.sops.yaml`). `secretdir/**` and `*.key` are git-crypt protected instead. Dual scheme: sops for YAML secrets, git-crypt for opaque files.
- `result` is a stale symlink into `/nix/store`; ignore it.

## Rebuild & Verification
- Rebuild (agents, default, passless, no FIDO): `systemctl start nixos-rebuild-agent` — no `sudo` (see trigger mechanism below). Run it **backgrounded**: it blocks for the whole build. Poll `journalctl -u nixos-rebuild-agent -o cat` for `rebuild done (exit 0)`.
- Rebuild (human-only fallback, FIDO required): `sudo nixos-rebuild switch --flake /home/inti/my-little-flake`.
- Format: `nix fmt` (nixfmt-tree).
- `snip` (output trimmer): only for single simple commands — never for loops, conditionals, builtins, or piped output. Strip the `snip: no filter…` notice line before parsing JSON or machine-readable output. `snip` strips double quotes inside single quotes (breaks `sed 's/.*="//'` — use `awk -F'"'` forms instead) and cannot run `VAR=val cmd` env-prefixes (use `env VAR=val cmd`). Never trust `cmd | snip grep` emptiness as success — verify extractions by length/MATCH, not by absent output.
- When delegating to `@fixer`, scope edits to files explicitly listed in the phase task; never touch unrelated files even if they appear broken.
- File tools (`read`/`write`/`edit`) are workspace-scoped — edits outside the repo (e.g. `~/.config/opencode/`, `~/.omp/agent/`, `~/.agents/skills/`) must use bash heredoc or `python3`, not the file tools.

## Hash Management
- For any `fetchFromGitHub`/`fetchurl`/`fetchzip` use `nurl https://github.com/<owner>/<repo> <rev> 2>&1` to obtain `sha256-...`; for `cargoHash`/`vendorHash` run `nix build .#<pkg> 2>&1 | grep got:` - never leave `sha256-AAAA...` placeholder. New `pkgs/`/`modules/` files must be `git add`ed before `nix flake check` will see them.

## Impermanence / Persist
`stellar` is **not** stateless: `/` is a real btrfs subvolume (`@ROOT`), there is no tmpfs root and no `restore-root` wipe, and nothing snapshots `@HOME` per boot — so unpersisted home content normally survives a reboot. The persist lists exist for **rollback** safety: on a subvolume rollback or reinstall, `/persist` survives and everything else on `@HOME` does not. Anything meant to survive a rollback must be added to `environment.persistence."/persist"` (NixOS) or `home.persistence."/persist"` (home-manager). Currently merged: 29 system dirs + 2 system files, 80 home dirs + 3 home files. Full relation map — declaration sites, merged inventory, reverse audit of orphans, `$HOME` gap table, sops identity layout, and the eval commands that regenerate it — is in `docs/structure-map.md`; cross-session agent memory lives in `bd` (`bd remember persist-reverse-audit`, `system-persist-topology`, `persist-declaration-sites`, `config-map-relations`, `home-gap-table`, `sops-identity-layout`, `agent-state-parity`).
- Before adding any new stateful directory, check whether `home.persistence` or `environment.persistence` already covers it.
- If not, add the path to the appropriate persist block in the relevant module.
- After adding, rebuild and verify the path appears in the generated persist config.
- **Pre-seed before activating.** home-manager's bind mounts land *after* `linkGeneration`, so a brand-new persist entry first shows up as an EMPTY directory at the live path. Copy the existing content into `/persist/home/inti/<path>` (verify, then drop the old copy) *before* starting the rebuild — see the first-adoption trap noted in `home-manager/agent-manager.nix:13-15`.
- **Rebuild trigger.** `sudo -n systemctl start nixos-rebuild-agent` fails from an agent session (`no new privileges`), but plain `systemctl start nixos-rebuild-agent` **does work**: `/etc/polkit-1/rules.d/10-nixos.rules` opens with `polkit.addAdminRule(function … ["unix-user:inti", "unix-group:wheel"])`, registering `inti` as a polkit admin, so `auth_admin` succeeds with no prompt and no sudo. The later explicit `org.freedesktop.systemd1.manage-units` rule requires `wheel`, which `inti` is **not** in — the admin rule is the whole mechanism. Caveat: the unit is `Type=oneshot`, so `systemctl start` blocks until the build finishes (~16 min wall on stellar); a client-side timeout is NOT a failed start. Confirm progress with `pgrep -af nixos-rebuild` instead of assuming a hang.

## VCS
Git repo with git-crypt. `origin` is `ssh://git.disroot.org/me/my-little-flake.git`; README documents the radicle mirror workflow (`git push rad main` + `rad node start`). A `.jj` (jujutsu) repo also exists.

### SSH config ownership gate (read before any push)
Every path under `/nix/store` on this host presents as owned by **`65534:nogroup`**, not `root` — verified on `/nix/store` itself, `/nix`, and unrelated store paths; `/proc/self/uid_map` is identity, so this is not a namespace artifact. NixOS renders `/etc/ssh/ssh_config` as a store symlink whose `Include` targets (libvirt/systemd `ssh_config.d`) are therefore also 65534-owned. OpenSSH refuses any config file not owned by root or the invoking user, so **plain `ssh` and `git push` both die** with `Bad owner or permissions on /nix/store/.../ssh_config.d/...`.

- `/nix/store` is mounted **read-only**, so `chmod` fails with `EROFS`. There is no permissions fix, and sudo/chown is owner-gated. Do not file this as "needs a chmod".
- Durable fix already committed (`137aa52a`): `core.sshCommand = "ssh -F /home/inti/.ssh/config"` in `home-manager/core/git.nix`, plus `home.activation.materializeSshConfig` in `home-manager/core/ssh.nix` replacing the HM symlink with a 600 user-owned copy. **Plain `git push`/`fetch`/`ls-remote` therefore work with no env var.**
- **`bd dolt push` is the exception**: it spawns its own ssh and ignores `core.sshCommand`. Use the `bd-dolt-ssh` wrapper (from `home-manager/core/ssh.nix`), which scopes the `-F` bypass to that one call path: `bd-dolt-ssh push`. A global `GIT_SSH_COMMAND`/`home.sessionVariables` would also override `core.sshCommand` for every other remote and force `IdentityFile` selection from `~/.ssh/config` on hosts whose keys come from `SecurityKeyProvider` blocks. Until the wrapper is in your PATH, the equivalent is `GIT_SSH_COMMAND="ssh -F /home/inti/.ssh/config" bd dolt push`.
- Mode `777` on `~/.ssh/config` is a red herring — it is a symlink, and symlink modes are always 777.

### Concurrent lanes (shared repo)
- Never run bare `git commit` in a shared tree with parallel writers — it commits the whole index including other lanes' staged work. Always commit with an explicit pathspec of only your lane's files.
- Verify specialist completion claims independently (git status/diff + the relevant check, e.g. `nix flake check`) before closing beads issues — do not trust terminal summaries alone.
- Index unscramble before every commit: concurrent lanes stage constantly, so `git diff --cached --name-only` is never what you last left it. Right before committing, list cached paths, `git restore --staged` everything outside your lane's explicit pathspec (worktree files stay intact for their owners), and re-verify the cached stat shows only your files. Never `git stash` in a shared tree.

## Deskmat Cheatsheet Sync
- `home-manager/deskmat.nix` mirrors `home-manager/niri.nix` binds (opened with Mod+Shift+Slash). Any lane that adds, moves, or removes a keybind MUST update the matching deskmat row(s) in the same commit — same pathspec, no follow-up lane.
- Deskmat uses `Super+` naming for niri's `Mod+`. Keep `desc`/`example` truthful to the live action (check `niri.nix`, not memory).
- After editing: `nix-instantiate --parse home-manager/deskmat.nix` plus `nixfmt --check home-manager/deskmat.nix`.

## Packaging Custom Xontribs from Source

Some xontribs (e.g. `xontrib-fzf-completions`) aren't in nixpkgs and must be built from source via `buildPythonPackage`. The upstream `pyproject.toml` may use `setuptools_scm`, dynamic versioning, or missing dependencies that break the Nix build. Use `postPatch` to replace the entire `pyproject.toml` with a clean version, then add the xonsh entry point.

Critical details:
1. **Entry point group must be `xonsh.xontribs`** (with an **s**) — not `xonsh.xontrib`. Xonsh 0.24.x uses `importlib.metadata.entry_points(group="xonsh.xontribs")`. Most common mistake.
2. **The `postPatch` heredoc must use consistent indentation** for Nix's multi-line string (`''`) whitespace stripping.
3. **TOML uses double quotes only** — single quotes are invalid in TOML values.
4. **Create an empty `__init__.py`** for the Python package dir if the source only contains `.xsh` files.
5. **Place the package in `programs.xonsh.extraPackages`** (top-level), not `programs.xonsh.package.extraPackages` (the xonsh override). Top-level adds to `PYTHONPATH` via the xonsh wrapper. Load it from `config` with `xontrib load <name>` (matches the entry point name, e.g. `fzf_completions`).

### Template
```nix
(ps.buildPythonPackage {
  name = "xontrib-<name>";
  version = "<version>";
  format = "pyproject";
  src = pkgs.fetchFromGitHub {
    owner = "<owner>";
    repo = "<repo>";
    rev = "<rev>";
    hash = "sha256-...";
  };
  buildInputs = [
    pkgs.python314Packages.setuptools
  ];
  postPatch = ''
    cat > pyproject.toml <<TOML
    [project]
    name = "xontrib-<name>"
    version = "0.0.1"
    description = "..."
    readme = "README.md"
    requires-python = ">=3.8"
    license = { text = "..." }
    keywords = ["shell", "xonsh", "xontrib"]
    authors = [ { name = "...", email = "..." } ]

    [project.urls]
    "Homepage" = "https://github.com/..."

    [tool.setuptools]
    package-data = { "xontrib_<name>" = ["xontrib/*.xsh"] }

    [tool.setuptools.packages.find]
    exclude = ["docs*", "tests*"]

    [project.entry-points."xonsh.xontribs"]
    <name> = "xontrib_<name>"

    [build-system]
    requires = ["setuptools>=43.0.0", "wheel"]
    build-backend = "setuptools.build_meta"
    TOML
    mkdir -p xontrib_<name> && touch xontrib_<name>/__init__.py
  '';
  doCheck = false;
})
```

### Reference
Working implementation in `modules/nixos/xonsh.nix` ~lines 333-379 (the `xontrib-fzf-completions` build; a second example `xontrib-history-looseene` sits just above at ~lines 290-321). Note packages are built against `pkgs.python314Packages` in that file — match the surrounding versions when adding new ones.


<!-- BEGIN BEADS INTEGRATION v:1 profile:full hash:f65d5d33 -->
## Issue Tracking with bd (beads)

**IMPORTANT**: This project tracks work at **two tiers, and they are not interchangeable.**

- **Session-scoped work** → omp's native `todo` tool. Use it freely for in-session planning, phase breakdowns, and checklists. It is not durable: if it matters after the session ends, it does not belong here.
- **Durable, cross-session work** → **bd (beads)**. Anything that must outlive this session, or be shared across machines and agents, is a bead. State lives in `.beads/` (Dolt).
- **Never markdown TODO lists** as a substitute for either. A checklist in a plan file, a chat reply, or a scratch file is not tracking: it is invisible to the next session and to every other machine.
- **Never open a second durable tracker** (GitHub issues, a `TODO.md`, a dedicated linear clone) alongside `bd` — duplicate tracking systems are how work gets lost.

`bd prime` is **not** auto-injected under omp: the beads plugin was an opencode plugin, and omp does not load it. Run `bd prime` yourself if you want the full workflow context and command reference.

### Why bd?

- Dependency-aware: Track blockers and relationships between issues
- Git-friendly: Dolt-powered version control with native sync
- Agent-optimized: JSON output, ready work detection, discovered-from links
- Prevents duplicate tracking systems and confusion

### Quick Start

**Check for ready work:**

```bash
bd ready --json
```

**Create new issues:**

```bash
bd create "Issue title" --description="Detailed context" -t bug|feature|task -p 0-4 --json
bd create "Issue title" --description="What this issue is about" -p 1 --deps discovered-from:bd-123 --json
```

**Claim and update:**

```bash
bd update <id> --claim --json
bd update bd-42 --priority 1 --json
```

**Complete work:**

```bash
bd close bd-42 --reason "Completed" --json
```

### Issue Types

- `bug` - Something broken
- `feature` - New functionality
- `task` - Work item (tests, docs, refactoring)
- `epic` - Large feature with subtasks
- `chore` - Maintenance (dependencies, tooling)

### Priorities

- `0` - Critical (security, data loss, broken builds)
- `1` - High (major features, important bugs)
- `2` - Medium (default, nice-to-have)
- `3` - Low (polish, optimization)
- `4` - Backlog (future ideas)

### Workflow for AI Agents

1. **Check ready work**: `bd ready` shows unblocked issues
2. **Claim your task atomically**: `bd update <id> --claim`
3. **Work on it**: Implement, test, document
4. **Discover new work?** Create linked issue:
   - `bd create "Found bug" --description="Details about what was found" -p 1 --deps discovered-from:<parent-id>`
5. **Complete**: `bd close <id> --reason "Done"`

### Quality
- Use `--acceptance` and `--design` fields when creating issues
- Use `--validate` to check description completeness

### Lifecycle
- `bd defer <id>` / `bd supersede <id>` for issue management
- `bd stale` / `bd orphans` / `bd lint` for hygiene
- `bd human <id>` to flag for human decisions
- `bd formula list` / `bd mol pour <name>` for structured workflows

### Auto-Sync

bd automatically syncs via Dolt:

- Each write auto-commits to Dolt history
- Use `bd dolt push`/`bd dolt pull` for remote sync — via the `bd-dolt-ssh` wrapper where the SSH ownership gate applies (see *SSH config ownership gate*)
- No manual export/import needed!

### Important Rules

- ✅ Use bd for all DURABLE task tracking; use omp's `todo` tool for session-scoped work
- ✅ Always use `--json` flag for programmatic use
- ✅ Link discovered work with `discovered-from` dependencies
- ✅ Check `bd ready` before asking "what should I work on?"
- ❌ Do NOT create markdown TODO lists as a tracking system (a plan/notes checklist is fine; it is just not tracking)
- ❌ Do NOT use external issue trackers
- ❌ Do NOT duplicate tracking systems

For more details, see README.md and docs/QUICKSTART.md.

## Session Completion

**When ending a work session**, you MUST complete ALL steps below. Work is NOT complete until `git push` succeeds.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create issues for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **PUSH TO REMOTE** - This is MANDATORY:
   ```bash
   git fetch origin
   bd-dolt-ssh push   # bd dolt push, routed around the ssh_config ownership gate
   git push
   git status  # MUST show "up to date with origin"
   ```
   **NEVER attempt a rebase or `git stash` in the shared tree** — other lanes have uncommitted work that a rebase or stash sweep will destroy. `git fetch` + `git rebase <upstream-branch>` is only safe on a dedicated worktree (see *Concurrent lanes* and *SSH config ownership gate* above).
5. **Clean up** - Prune stale remote branches. Do NOT clear stashes: in a shared tree, `git stash` belongs to other lanes.
6. **Verify** - All changes committed AND pushed
7. **Hand off** - Provide context for next session
8. **Agent notes write-back** - Append ONE dated summary entry per finished task to `~/Documents/Notes/Agent-Knowledge.md` (`## YYYY-MM-DD HH:MM — <title>` + what was delivered and how to use it, 3-6 lines, newest at end). Long research/reference writeups go in their OWN note file + a 3-line pointer here.

**CRITICAL RULES:**
- Work is NOT complete until `git push` succeeds
- NEVER stop before pushing - that leaves work stranded locally
- NEVER say "ready to push when you are" - YOU must push
- If push fails, resolve and retry until it succeeds

<!-- END BEADS INTEGRATION -->

## Session Start

**When starting a work session**, you MUST restore context before asking the user anything. A fresh session following this block restores bd issues + omp memory + lemma memory + the active omp plan + inbox with zero interview.

omp has no session-start hook, so the convention block in this file **IS** the mechanism — nothing else will run it for you.

**MANDATORY WORKFLOW:**

1. **Beads issues (durable)** - Restore issue context:
   ```bash
   bd ready --json
   ```
   `bd prime` is **not** auto-injected under omp: the beads plugin that used to inject it was an opencode plugin and omp does not load it. Run `bd prime` yourself if you want the full workflow context and command reference.
2. **omp native memory** - Recall persistent knowledge via omp's `recall` (specific facts) and `reflect` (synthesis across memories); backend `mnemopi`, DB `~/.omp/agent/agent.db`. Never re-derive a saved fact.
3. **Lemma memory** - Complement (do not replace) omp's native memory with the lemma MCP via `memory_read` — cross-session DB at `~/.lemma/lemma.db`, declared in `~/.omp/agent/mcp.json`. Never re-derive a saved fact; lemma recall is opt-in, so this step is on you.
4. **Active plan** - Read the active plan under `.omp/plans/` (omp's `plan.autosave` target). If the directory is empty or absent, there is no active plan — note it and continue.
5. **Agent inbox** - If `~/Documents/Notes/Agent-Inbox.md` exists, parse unchecked items into `bd create` (archive with bd IDs so re-runs never duplicate); if absent, skip without error (the inbox file is created by a follow-up task — this wording is forward-compatible). `Agent-Inbox.md` is the ONLY agent inbox — never create another inbox file. Privacy: the only two agent-readable notes are `Agent-Inbox.md` and `Agent-Knowledge.md` — never `ls`, glob, or read any other file under `~/Documents/Notes/` (other notes are the user's, not the agent's).
6. **Summarize** - State back the ready work + active plan + any inbox items in one short brief, then start. Zero interview questions about anything covered above.

**CRITICAL RULES:**
- Restore FIRST, ask later — never interview the user for context this block recovers.
- If a step's source is missing (no plan under `.omp/plans/`, empty `.beads/`, no inbox file), note it and move on — never block on absent state.
- NEVER skip the memory recall (omp `recall`/`reflect` plus lemma `memory_read`) — unsaved-looking "new" questions are usually already-answered memories.

## Delegation & Commit Hygiene (learned 2026-09-08)
- Parallel fan-out (owner order 2026-09-16, lane discipline removed): no cap on concurrent model-heavy lanes — expect 429 bursts under free quota when lanes collide (prior evidence: 7-parallel sweep 429'd every lane at once, r6g 2026-09-14). On quota exhaustion fail over to the rotator pool (VM B tunnel :18024, mutual-watchdog pair).
- Beads hook trap: the repo's pre-commit hook auto-stages `.beads/issues.jsonl` into worker commits. Worker commits use explicit pathspecs (`git add <files>`, never `git add .`). After EVERY commit, verify with `git show --stat HEAD`; if issues.jsonl was swept in, contain with `git reset --soft HEAD~1` + `git restore --staged .beads/issues.jsonl` + re-commit with `--no-verify` (never amend a pushed/shared commit to fix this). `--no-verify` is the containment escape for this trap only, never a routine flag.
- `[~]` blocked-todo convention: when a plan todo is blocked (needs fork changes, an owner decision, or a dead external dependency), mark it `- [~]` (never `[x]`, never leave `[ ]` silently), write a 4-section degraded note (proven-working / blocked-why / no-in-scope-fix / follow-up-ref) under `.omp/evidence/<plan>/`, file a bd follow-up issue with acceptance criteria, and update the plan itself so the next session sees it.
- Advisor (omp `advisor.enabled`, review priorities in root `WATCHDOG.md`): `<advisory>` notes are weighed, not obeyed. **Filing is automatic**: the `advisor-to-bd` hook (`home-manager/omp.nix`, deployed to `~/.omp/agent/hooks/`, injected by the PATH `omp` wrapper) runs `bd create` once per distinct `severity="concern"|"blocker"` advisory (p1 bug for blocker, p2 task for concern; dedup by body hash in `<cwd>/.omp/advisor-bd-filed.json`; failures in `<cwd>/.omp/advisor-bd-filed.errors.log`). Do NOT hand-file those — it duplicates. Your job is the reply: say why you reject a false positive, and close the auto-filed bead (`bd close <id> --reason ...`) when you acted on it or it was wrong. Hook only loads for sessions started after the wrapper deploy, via `omp` on PATH (not `~/.omp/.../omp` store paths). Advisor transcripts live at `<session>/__advisor.jsonl` (also `/advisor dump`); the advisor keeps no cross-session memory, so recurring concerns get promoted into `WATCHDOG.md`.
- `git add` generalization: ANY new file referenced by the flake (pkgs/, modules/, home-manager/, or elsewhere) must be `git add`ed before evaluation/rebuild/flake-checks, else the flake cannot see it (applies beyond pkgs//modules/).
- Untracked-sibling eval recipe (shared tree, Sep-17, 4 hits): a sibling lane's untracked file (e.g. `home-manager/music-beets.nix`) breaks YOUR lane's eval/rebuild even though it isn't yours. Stage it for eval only (`git add <sibling-file>`), run the eval/rebuild, then `git restore --staged <sibling-file>` before committing — and commit with an explicit pathspec of only your lane's files. Leave the worktree file in place, never commit another lane's file.
- Never amend pushed/shared commits, and never run `bd edit` ($EDITOR blocks agents; use `bd update` / `bd create` / `bd close` with flags instead).
- Secret-text ban: never place a secret value, token, key, or credential in edits, commit messages, evidence, or logs. Read secrets from disk inside scripts, print status codes or boolean/length-only checks, write new key files with mode `0600` (pattern at `modules/nixos/system/system.nix:474-478`), and shred sandbox copies when done. Dual scheme per the Repository Layout entry: sops-encrypted YAML (tracked, key names visible, values encrypted) versus git-crypt opaque files.
