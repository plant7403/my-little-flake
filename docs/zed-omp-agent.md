# OMP external agent — Zed (omp-acp adapter)

From https://github.com/jiwangyihao/omp-acp/blob/main/docs/compatibility/zed.md.

Usage: published `npm` (`npx -y omp-acp`) or local checkout.
Local checkout uses adapter source (e.g. `src/index.ts`) via `node --import tsx`.

Repo provides `programs.omp.enable` (`home-manager/omp.nix`) — `omp` binary
on PATH; `OMP_ACP_RUNTIME_COMMAND` should point to the actual `omp` executable
(wrapped or store path; check `which omp` after rebuild).

Local Zed `agent_servers` snippet (paste into Zed settings, e.g.
`~/Library/Application Support/Zed/settings.json` or `~/.config/zed/settings.json`):

```json
{
  "agent_servers": {
    "omp-acp-local": {
      "type": "custom",
      "command": "node",
      "args": [
        "--import", "tsx",
        "/path/to/omp-acp/src/index.ts"
      ],
      "env": {
        "OMP_ACP_RUNTIME_COMMAND": "omp"
      }
    }
  }
}
```

For `npx -y` (published package, no checkout):

```json
{
  "agent_servers": {
    "omp-acp-npx": {
      "type": "custom",
      "command": "npx",
      "args": ["-y", "omp-acp"],
      "env": {
        "OMP_ACP_RUNTIME_COMMAND": "omp"
      }
    }
  }
}
```

Notes per doc:
- Do NOT set a static `--tools` allowlist; adapter derives from OMP settings.
- `OMP_ACP_RUNTIME_ARGS_JSON` / `OMP_ACP_AGENT_DIR` exist only for fixtures.
- Permission prompts bridge to ACP `session/request_permission`; `select`/`input`/`editor`/Ask not supported.
- Verify with `dev: open acp logs` in Zed after load.
