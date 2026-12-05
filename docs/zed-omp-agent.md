# OMP external agent — Zed (omp-acp adapter)

From https://github.com/jiwangyihao/omp-acp/blob/main/docs/compatibility/zed.md.

## Integrated setup (this machine)

`omp` comes from the `omp-nix` overlay (`pkgs.oh-my-pi`); on this machine it is
on PATH from the imperative `~/.nix-profile/bin`, not from home-manager.
`home-manager/zed/default.nix` declares `agent_servers.omp-acp` to run
`npx -y omp-acp` and points `PI_CONFIG_FILES` at
`~/.config/zed/omp-acp-rpc.yml`, which the same module manages.

The config scopes `enabledModels` to role aliases (`@default`, `@plan`, …).
omp resolves them against `~/.omp/agent/config.yml` on every launch, so model
changes need no config regeneration. Do not pin `default_config_options.model`
in Zed settings — the adapter advertises the runtime's current model.

Why scoped: an earlier full-catalog model list was followed by `session/new`
failures; a role-scoped list was verified to work. The exact frame-limit
mechanism was not verified.

Live Zed settings (`~/.config/zed/settings.json`):

```json
{
  "agent_servers": {
    "omp-acp": {
      "type": "custom",
      "command": "npx",
      "args": ["-y", "omp-acp"],
      "env": {
        "OMP_ACP_RUNTIME_COMMAND": "omp",
        "PI_CONFIG_FILES": "/home/inti/.config/zed/omp-acp-rpc.yml",
        "PATH": "...must include the profile bin with omp and npx..."
      }
    }
  }
}
```

## Manual snippet (no home-manager)

Same config file works without the Nix module; keep the role aliases there and
do not replace them with a literal model id:

```json
{
  "agent_servers": {
    "omp-acp-npx": {
      "type": "custom",
      "command": "npx",
      "args": ["-y", "omp-acp"],
      "env": {
        "OMP_ACP_RUNTIME_COMMAND": "omp",
        "PI_CONFIG_FILES": "/home/inti/.config/zed/omp-acp-rpc.yml"
      }
    }
  }
}
```

Notes per upstream doc:
- Do NOT set a static `--tools` allowlist; adapter derives from OMP settings.
- `OMP_ACP_RUNTIME_ARGS_JSON` / `OMP_ACP_AGENT_DIR` exist only for fixtures.
- Permission prompts bridge to ACP `session/request_permission`; `select`/`input`/`editor`/Ask not supported.
- Verify with `dev: open acp logs` in Zed after load.
