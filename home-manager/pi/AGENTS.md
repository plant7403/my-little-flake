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
- Health: `GET :8000/v1/models` is **not** a health signal — the proxy answers it **locally**
  from a static fallback, never contacting Zen. Gate on a real `POST :8000/v1/messages`
  round-trip with **`space-bunny-free`**: a 200 there is a completed upstream round-trip to
  Zen, so it proves the message path end to end. The rotator's own status is `:8001`
  `/status` + `/health`.
  - Do **not** probe any other advertised id: every one of them is session-backed (the proxy
    logs "not served directly but is reachable via session upstream" for all of them), and
    that fallback served 19 requests against 294 failures over 24h — ~6% (2026-10-08). A
    probe on one of those puts your check behind a coin flip.
  - The response **body is not part of the health signal**, and must not be asserted.
    `space-bunny-free` is a reasoning model: it returns 200 with **empty** text at
    `max_tokens` 8, 16 and 32, because the budget is spent on reasoning tokens. Chasing a
    non-empty body would push the check onto a session-backed id and reintroduce the ~6%
    failure. See `home-manager/pi.nix`.
  - Retry the probe a few times for transient network/WARP faults (egress rotates every
    300s); do not retry to work around a model that is genuinely down.
- If quota 429s on a direct provider, fail over to the pool — never invent keys.
