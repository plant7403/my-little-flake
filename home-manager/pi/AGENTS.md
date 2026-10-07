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

- The Zen free-model pool is the local systemd **system** service `ip-rotator-proxy.service`
  on `127.0.0.1:8000` (`hosts/stellar/services/ip-rotator-proxy.nix`). The old dual-VM
  tunnels `:18023`/`:18024` are dead — curl to `:18024` is refused (http_code 000) — and
  the old oplire `:8080` has no listener. Never point config at those.
- Health: `GET :8000/v1/models` is **not** a health signal (static 200 fallback on upstream
  error). Gate on a real `POST :8000/v1/messages` round-trip, model `mimo-v2.6-flash-free`,
  which returns a literal `PONG`. The rotator's own status is `:8001` `/status` + `/health`.
- If quota 429s on a direct provider, fail over to the pool — never invent keys.
