# Agent of Empires (AoE) + OpenCode integration

## Permanent config (home-manager)

After `nh os switch`:

| What | Where |
|------|-------|
| `aoe` package | `home-manager/programs.nix:75` |
| tmux status bar | `home-manager/core/zsh.nix` — `aoe tmux status` in `status-right` |
| shell aliases | `home-manager/programs.nix` — `aoe-new`, `aoe-status`, `aoe-focus`, `aoe-web`, `aoe-sessions` |
| shell functions | `home-manager/programs.nix` — `aoe-watch`, `aoe-consume` |
| systemd service | `home-manager/programs.nix` — `aoe-focus-watcher.service` (auto-start) |
| persist dirs | `home-manager/programs.nix` — `.local/share/aoe`, `.config/aoe` |
| per-project config | `.agent-of-empires/config.toml` |

### Quick start

```bash
# Create a session with opencode
aoe-new

# View all sessions
aoe-status

# Start web dashboard
aoe-web
# open http://localhost:8080

# Start focus watcher (auto-attaches urgent/error sessions)
aoe-watch &

# Consume a session (worktree takeover)
aoe-consume <survivor-id> <victim-id>
```

### Systemd auto-start

```bash
systemctl --user start aoe-focus-watcher   # manual start
systemctl --user status aoe-focus-watcher  # check status
systemctl --user stop aoe-focus-watcher    # stop
```

## Trial scripts (ops/aoe/)

Standalone scripts for quick testing without home-manager rebuild:

- `ops/aoe/aoe-trial-setup.sh` — prereq check + nix run aoe-with-web
- `ops/aoe/aoe-focus-watch.sh` — focus watcher with config options
- `ops/aoe/aoe-overseer-loop.sh` — overseer tmux session + status feed
- `ops/aoe/aoe-consume.sh` — consume script with worktree info
