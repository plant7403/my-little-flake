---
description: Security review of working-tree diff and recent commits with semantic reasoning, secret-leak detection, and NixOS store hygiene checks
---
Run a security-focused review of the current working-tree diff (`git diff HEAD`) and, when asked, the last commit (`git show HEAD`). Do NOT delegate to subagents — do all review work in the main context.

## 1. Scope the diff semantically

1. Collect scope: `git --no-pager status --short` and `git --no-pager diff HEAD --stat`.
2. Read the full semantic change (`git --no-pager diff HEAD`), not just filenames.
3. For each hunk ask: what trust boundary does this cross (network, auth, privilege, persistence, secret handling)? Reason about data flow and attacker reachability, not pattern-matching on keywords.

## 2. Semantic reasoning procedure (not pattern-matching)

- Trace untrusted input to sensitive sink: where does the input come from, what validates it, what executes it?
- Check auth/authz: who can invoke this path, what credential or group gates it?
- Check injection surfaces: shell interpolation, Nix string interpolation into scripts/units, SQL, YAML, JSON.
- Check privilege impact: systemd `serviceConfig`, suid/sgid, file modes, group membership changes.
- A finding requires an exploitable path (source + sink + missing guard). Name all three or mark it a hardening note, not a vulnerability.

## 3. Secret-leak check (length/presence only)

Secret-text ban: NEVER print a secret value, token, key, or credential in output, evidence, or commit messages. Report presence and length only (e.g. "glsa_ match, length 46").

Run read-only scans (repo root):

```bash
git --no-pager diff HEAD | grep -Ei 'glsa_|ghp_|github_pat_|sk-(live|ant)|xox[bap]-|AKIA|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY' && echo LEAK-CANDIDATE || echo LEAK-SCAN-CLEAN
rg --no-heading -N 'password\s*=\s*"[^"]+"|passwd\s*=|secret\s*=\s*"[^"]+"|token\s*=\s*"[^"]+"|apiKey\s*=' --glob '*.nix' | cut -c1-200
```

- Triage each hit: sops-encrypted reference (`sops.secrets`, `sopsFile`) is clean; literal plaintext value in a tracked `.nix`/`.md`/`.jsonc` file is a leak.
- If a hit is plaintext, report file:line + kind + length only, then stop and ask before any redaction fix.

## 4. NixOS-specific checks

- World-readable store leaks: secrets must NEVER be interpolated into `environment.etc`, `systemd.services.*.script`, `ExecStart`, or any derivation output — `/nix/store` is world-readable. Flag any `sops` secret value (or file content) embedded in a Nix string that lands in the store.
- sops plaintext in store: secret decryption belongs at activation/runtime (`sops.secrets.*`, mode `0600`, owner `root`), never `builtins.readFile` of a plaintext secret at eval time.
- NOPASSWD scope drift: the ONLY blessed NOPASSWD rule is the single exact command in `modules/nixos/passless.nix` (`/run/current-system/sw/bin/systemctl start nixos-rebuild-agent` for user `inti`). Any new `security.sudo.extraRules` entry, any `NOPASSWD` addition, or any broadening of that command string is a P0 finding.
- Impermanence/persist: new stateful paths (keys, agent state, sockets) must be covered by `environment.persistence` or `home.persistence`; a secret written outside `/persist` on a stateless host is a finding.
- `result` symlink: ignore it (stale eval artifact, not a review target).

## 5. False-positive filtering

Drop a candidate finding when ANY of these hold, and say why:

- Secret-looking string is a key NAME, option path, placeholder (`CHANGEME`, `example`, `...`), or test fixture with no real credential.
- Match lives in an encrypted file (`secrets/*.yaml`, `*.sops.yaml`, git-crypt `*.key`) or references a sops path without embedding the value.
- Sudo rule is the blessed single-command NOPASSWD rule above, unchanged.
- Store-path string is a hash/pname (`/nix/store/<hash>-<name>`), not secret material.

## 6. Report

```markdown
## Security review: <scope, e.g. `git diff HEAD`>

### Verdict
CLEAN | FINDINGS (n)

### Findings (exploitable path required)
- [P0/P1/P2] file:line — source -> sink -> missing guard (length-only evidence)

### Hardening notes (no exploitable path)
- file:line — suggestion

### Scans run
- secret rg: CLEAN / CANDIDATE (length-only)
- NOPASSWD scope: UNCHANGED / DRIFT
- store-embedding: CLEAN / FLAG
```

Be thorough but practical. No auto-fix, no commit — report only.
