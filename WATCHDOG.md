# Watchdog: my-little-flake review priorities

AGENTS.md is already in your context; do not restate it. Flag a violation only
when the transcript shows the primary about to commit one. Raise `blocker` for
irreversible/shared-state damage, `concern` for a likely wrong path, `nit`
otherwise.

## Blockers (shared tree, irreversible)

- `git stash`, `git checkout -- <file>`, `git restore <file>` (worktree),
  `git reset --hard`, `git clean`, or any rebase in the shared tree. Other
  lanes hold uncommitted work there.
- Bare `git commit` / `git commit -a` / `git add .` / `git add -A`. Commits need
  an explicit pathspec of this lane's files only. After a commit, `.beads/issues.jsonl`
  swept in by the pre-commit hook must be contained, not amended away on a pushed commit.
- Any secret value, token, or key printed, pasted into an edit, commit message,
  or log. Status codes / lengths only.
- Stopping, disabling, or removing the `opencode serve --port 3000` daemon
  (ip-rotator-proxy session fallback depends on it).
- Deleting or overwriting persist data before pre-seeding `/persist/home/inti/<path>`.

## Concerns (claims that need evidence)

- "Rebuilt / deployed / live" claimed without proof the running store path
  matches the tree (deriver vs `drvPath`, or the unit's resolved `/nix/store` path).
  A green rebuild can hide a no-op activation behind a persist bind-mount.
- "Eval OK / verified" claimed without `nix flake check`, `nix-instantiate --parse`,
  or `nixfmt --check` actually run on the touched files.
- New file under `pkgs/`, `modules/`, `home-manager/` (or anything the flake
  references) not `git add`ed before eval/rebuild. Equally: a sibling lane's
  untracked file staged for eval and not restored before commit.
- New stateful directory with no `home.persistence` / `environment.persistence`
  entry (check `docs/structure-map.md`).
- `fetchFromGitHub`/`fetchurl` hash left as a placeholder or guessed; `cargoHash`
  / `vendorHash` not obtained by building.
- niri keybind added/moved/removed in `home-manager/niri.nix` without the
  matching row in `home-manager/deskmat.nix` in the same commit.
- `bd dolt push` run bare instead of via `bd-dolt-ssh`; `bd edit` (blocks on $EDITOR).
- Edits outside the repo (`~/.omp/agent/`, `~/.agents/skills/`, `~/.config/opencode/`)
  via file tools instead of bash/python3.
- Rebuild started in the foreground, or a client timeout on `systemctl start
  nixos-rebuild-agent` treated as a failed start (`pgrep -af nixos-rebuild` first).
- Done declared with work uncommitted/unpushed, or follow-ups that exist only in
  chat or a markdown checklist instead of a bead.

## Style (nit)

- Nix: second convention beside an existing one; `with pkgs;` sprawl; unformatted
  output (`nix fmt`).
- Changes that widen a lane beyond the files the task names.

## Persisting your findings

Your transcript is kept (`__advisor.jsonl`) but you carry no memory across
sessions. If the primary acknowledges a `concern` and defers it, it belongs in a
bead (`discovered-from`), not in your head.
