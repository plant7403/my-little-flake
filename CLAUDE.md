# Project Instructions for AI Agents

This file provides instructions and context for AI coding agents working on this project.

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:ca08a54f -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

## Session Completion

**When ending a work session**, you MUST complete ALL steps below. Work is NOT complete until `git push` succeeds.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create issues for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **PUSH TO REMOTE** - This is MANDATORY:
   ```bash
   git pull --rebase
   bd dolt push
   git push
   git status  # MUST show "up to date with origin"
   ```
5. **Clean up** - Clear stashes, prune remote branches
6. **Verify** - All changes committed AND pushed
7. **Hand off** - Provide context for next session

**CRITICAL RULES:**
- Work is NOT complete until `git push` succeeds
- NEVER stop before pushing - that leaves work stranded locally
- NEVER say "ready to push when you are" - YOU must push
- If push fails, resolve and retry until it succeeds
<!-- END BEADS INTEGRATION -->


## Build & Test

_Add your build and test commands here_

```bash
# Example:
# npm install
# npm test
```

## Architecture Overview

_Add a brief overview of your project architecture_

## Conventions & Patterns

- `home-manager/deskmat.nix` mirrors `home-manager/niri.nix` binds (opened with Mod+Shift+Slash). Any lane that adds, moves, or removes a keybind MUST update the matching deskmat row(s) in the same commit — same pathspec, no follow-up lane. Deskmat uses `Super+` naming for niri's `Mod+`.
- After editing deskmat: `nix-instantiate --parse home-manager/deskmat.nix` plus `nixfmt --check home-manager/deskmat.nix`.
- **SSH config ownership gate.** All of `/nix/store` is owned by `65534:nogroup`, so NixOS's `/etc/ssh/ssh_config` symlink and its `Include` targets are too, and OpenSSH rejects them (`Bad owner or permissions on /nix/store/...`). The store is read-only, so no chmod can fix it. `git push`/`fetch` work as-is via `core.sshCommand` (see AGENTS.md), but **`bd dolt push` needs the `bd-dolt-ssh` wrapper** — it spawns its own ssh and ignores `core.sshCommand`; do not set a global `GIT_SSH_COMMAND`, which would break `IdentityFile` selection on the SK-key hosts. Never `git pull --rebase` or `git stash` in this shared tree.
