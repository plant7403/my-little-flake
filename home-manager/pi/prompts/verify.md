# Verify Nix changes (fast-by-default)

Run on every touched `.nix` file before reporting done:

1. New file referenced by the flake? `git add` it first (eval can't see untracked files).
2. `nix-instantiate --parse <file>` — must exit 0.
3. `nixfmt --check <file>` (touched files only).
4. Or call the `nix_verify` tool with the file list.

Full `nix flake check` (12-15 min) is mandatory only before triggering
`nixos-rebuild-agent` — never per task under load.

After any commit: `git show --stat HEAD` — if `.beads/issues.jsonl` was swept
in by the hook, contain with `git reset --soft HEAD~1` +
`git restore --staged .beads/issues.jsonl` + re-commit `--no-verify`.
