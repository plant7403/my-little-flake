# pi global instructions (stellar)

NixOS flake host `stellar`, user `inti`. Repo: `/home/inti/my-little-flake`
(full conventions in its `AGENTS.md` — read it when working in the repo).

## Shell (non-interactive, no TTY)

- No editors/pagers (`vim`, `less`, `man` hang). No `git add -p`, `git rebase -i`, `bash -i`.
- Prefer flags: `git --no-pager`, `git commit -m`, `merge --no-edit`, `sudo -n`, `ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new`.
- `snip` trimmer: single simple commands only, never loops/pipes.

## Secrets (absolute)

- Never place secret values/tokens/keys in edits, messages, logs, or tool params.
- Never read `/run/secrets/*` or `*.key` (guard extension blocks this).
- New key files mode `0600`. SOPS YAML mutations via `sops` CLI only.

## Verification (Nix)

- Per task: `/verify` or `nix_verify` tool (`nix-instantiate --parse` + `nixfmt --check` on touched files).
- Full `nix flake check` only pre-rebuild (12-15 min). New flake files must be `git add`ed first.
- Rebuild: `sudo /run/current-system/sw/bin/systemctl start nixos-rebuild-agent` (agents, passless).

## Issues

- `bd` CLI via beads tools (`beads_ready` before work, claim, close with reason). No markdown TODOs.
- Commits: explicit pathspec of your files only, never bare `git add .` / `git commit`.

## Providers

- Default `my-opencode` runs through the local oplire proxy (`:8080`, text + tools).
  If quota 429s, wait or check `systemctl status oplire-daemon` — never invent keys.
