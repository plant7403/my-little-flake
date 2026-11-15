# Structure map — config, home, and system

Relation map of where every file on `stellar` comes from and what survives a rollback.
Generated 2026-10-02. Authoritative source is the **evaluated** config, not this file — regenerate with
`nix eval .#nixosConfigurations.stellar.config...` (commands in [§9](#9-regenerating-this-map)).

Companion agent memory (survives repo history, injected at `bd prime`):
`bd remember persist-reverse-audit`, `system-persist-topology`, `persist-declaration-sites`,
`config-map-relations`, `home-gap-table`, `sops-identity-layout`, `agent-state-parity`.

---

## 1. The four layers, and what each one owns

```
flake.nix                                     flake text (nixos-unstable)
  └─ hosts/stellar/configuration.nix           host = {common, stellar}; modules.impermanence
       └─ modules/nixos/*.nix   (32 files)     system layer  → /nix/store/…-nixos-system-stellar-…
            └─ modules/nixos/system/frameworks.nix
                 picks the home-manager variant ("stellar.nix")
                 └─ home-manager/home.nix       user layer   → …-home-manager-files  (~342 paths)
                      └─ core/ desktop/ zed/ + programs.nix sops.nix persist.nix agent files

  layer 1  nix store links   HM + NixOS files appear in $HOME as SYMLINKS
  layer 2  impermanence      tmpfiles rules bind-mount /persist OVER some of those paths
  layer 3  user services     sops-nix decrypts secrets, passless, syncthing
  layer 4  /run tmpfs        /run/keys, /run/secrets.d, /run/secrets-for-users,
                             /run/credentials/@encrypted, /run/wrappers, /run/user/1000
```

Layer 2 shadows layer 1: a path can be an HM symlink **and** a bind mount. That is normal, not a conflict.
The HM symlink layer is verified healthy — 342/342 managed paths live. It needs no repair.

## 2. Storage topology — this host is *not* stateless

One LUKS2 container `/dev/mapper/nvme-crypt` holding btrfs. Nine subvolumes
(`hosts/stellar/disk-config.nix:45-118`), all `zstd:1,noatime,discard`:

| Subvolume | Mountpoint | Persistence needed? |
|---|---|---|
| `@ROOT` | `/` | n/a — real subvolume, not tmpfs |
| `@HOME` | `/home` | yes — this is what `/persist` protects |
| `@NIX` | `/nix` | no — own subvolume |
| `@PERSIST` | `/persist` | no — own subvolume |
| `@LOG` | `/var/log` | no — own subvolume |
| `@SNAPSHOTS` | `/.snapshots` | no |
| `@BEESHOME` | `/.beeshome` | no — own subvolume |
| `@SWAP` | `/.swapvol` | n/a (16G swapfile) |
| `@HOME/.snapshots` | mountpoint commented out (`disk-config.nix:96`) | not mounted |

disko's `postCreateHook` (`disk-config.nix:33-44`) snapshots `@ROOT-BLANK` / `@HOME-BLANK` **once, at
format time**. No per-boot snapshotting exists.

**The persistence model in one sentence:** persistence exists for *rollback* safety, not statelessness —
`/` is a real subvolume, so unpersisted home content normally survives a reboot; it is at risk the moment a
subvolume rollback or reinstall happens, at which point `/persist` survives and everything else on `@HOME` does not.

Bound from `@PERSIST` by `core/syncthing.nix` + `core/git-sync.nix` (not by `persist.nix`):
`~/Music ~/DCIM ~/Pictures ~/Sync ~/42 ~/my-little-flake`. The repo itself already lives on `@PERSIST`.

## 3. Where persistence is declared — 16 sites, merged

`home.persistence` and `environment.persistence` merge across every module, so **no single file is the
source of truth**. Grepping source yields fragments; only eval yields the truth.

System layer (29 dirs, 2 files):

| File | Gate / scope |
|---|---|
| `modules/nixos/impermanence.nix:27` | imports `inputs.impermanence.nixosModules.impermanence`, gate `modules.impermanence.enable` |
| `modules/nixos/system/system.nix:214` | wifi credentials, `lib.optionals` on the same gate |
| `modules/nixos/session-sandbox.nix:41` | `mkIf` on the same gate |
| `modules/nixos/tailscale.nix:72` | `mkIf cfg.impermanence` |
| `modules/nixos/searx.nix:110` | searx + local redis |
| `hosts/stellar/configuration.nix:56,143` | sets `modules.impermanence` |

Home layer (79 dirs, 2 files):

| File | Scope |
|---|---|
| `home-manager/persist.nix` | the bulk (44 dirs) |
| `home-manager/core/{direnv,git-sync,git,gpg,radicle,ssh,syncthing,zsh}.nix` | per-module `home.persistence."/persist"` blocks |
| `home-manager/desktop/{chromium,easyeffects,element,ffpwa,firefox,freetube}.nix` | per-module blocks |
| `home-manager/deskmat.nix` | per-module block |
| `home-manager/sops.nix:57-63` | the only home **files** entry: `.config/sops/age/keys.txt` |

## 4. Persisted inventory (merged)

**System — 29 dirs.** `/etc/NetworkManager/system-connections`, `/root`, `/srv`,
`/var/lib/{NetworkManager,bluetooth,btrfs,fprint,fwupd,immich,lastlog,libvirt,nixos,opencode-ip-rotator,passless-agent,passless-agent/audit,pcrlock.d,power-profiles-daemon,private/gitea-runner,sbctl,sess-s0,sops-nix,systemd/coredump,systemd/rfkill,systemd/timers,tailscale,upower,usbguard}`,
`/var/log/journal`, `/var/spool`. **Files:** `/etc/machine-id` (symlink), `/var/cache/locatedb`.

**Home — 80 dirs.** `.BitwigStudio .claude .DecSync .Secret .cache/{opencode,tealdeer,thumbnails}
.config/{Bitwarden,BraveSoftware,Element,FreeTube,Signal,VirtualBox/,agent-manager,agent-of-empires,beets,bt,direnv,easyeffects,herdr,keepassxc,niri,noctalia,obsidian,opencode,passless,rbw,syncthing,zed}
.gnupg .herdr .hermes .lemma .librewolf/ .librewolf/native-messaging-hosts/
.local/share/{DBeaverData,Grayjay/,PrismLauncher,Steam,bt,direnv,easyeffects,firefoxpwa,keyrings,niri,noctalia-thunderbird-companion,opencode,opencode-benchmark-dashboard,passless,rbw,zed,zsh}
.local/state/{lock-agent,noctalia,opencode,opencode-dispatcher,power-tier-switch,syncthing}
.mozilla/native-messaging-hosts/ .omp .pi .radicle .ssh .steam .thunderbird .tmux
42 Bitwig\ Studio Campus DCIM Documents Documents/Notes Downloads Music Pak-Unity Pictures Projects Sync
VirtualBox\ VMs my-little-flake`.
**Files:** `.cache/keepassxc/keepassxc.ini`, `.config/sops/age/keys.txt`, `.config/sops-mcp-age-key.txt`.

## 5. Reverse audit — declared vs. on-disk (2026-10-02)

| Relation | Result |
|---|---|
| Declared home dirs materialized in `/persist/home/inti` | **80/80** — no gaps |
| Declared home files materialized | **3/3** |
| Declared system dirs materialized | **27/29** — see below |
| Declared-but-absent system dirs | `/var/lib/passless-agent/audit` (parent exists; created on first audit write), `/var/lib/private/gitea-runner` (service dormant, never written). Both self-healing, not gaps. |

### Orphans — in `/persist`, never declared, therefore never bind-mounted

| Path | Size | Verdict |
|---|---|---|
| `/persist/home/inti/.vscode-oss` | 889B | `argv.json`, `cli/`, `extensions/`, `extensions.backup/`. `~/.vscode-oss` is **empty** — VSCodium's extension dir is unreachable. Leftover from a dropped declaration. |
| `/persist/home/inti/.vscode-oss-shared` | 24K | `sharedStorage/state.vscdb` + backup — VSCodium extension state, same story. |
| `/persist/home/inti/.z` | 0 | stale; live zoxide data (172K) is on `@HOME` |
| `/persist/var/lib/clamav` | 0 | stale |
| `/persist/var/lib/yggdrasil` | 0 | stale |
| `/persist/var/lib/cloudflare-warp` | 36K | reconnectable network state |
| `/persist/var/lib/secrets` | — | **stale** — `shadow`/`passwd`/`group`, owner `nobody:nogroup`, Aug 6. The wiring is commented out at `modules/nixos/system/yoyoyo.nix:17-25,38-42,75`. Do not restore. |
| `/persist/.beeshome`, `/persist/root`, `/persist/srv` | 0 | declared-but-unused; `/.beeshome` is its own subvolume |

### Unexplained

`/persist/KEYFILE` — 2048B, mode `0644`, 4 lines, no PEM/age markers, **zero references anywhere in the
repo**. Not inspected (contents are potentially a key). Flagged for the owner: confirm and delete or adopt.

## 6. `$HOME` three-state classification

| State | Meaning | Action |
|---|---|---|
| HM-symlinked | regenerated every rebuild | nothing |
| Persisted (80 dirs + 3 files) | bind-mounted from `@PERSIST`, rollback-safe | nothing |
| **Neither** | stateful and at risk | candidates below |

Unpersisted and stateful (>5MB):

- **Fixed 2026-10-03:** `.claude` (299M of Claude Code session history, todos, file-history) and
  `.config/sops-mcp-age-key.txt` (the MCP age identity, §7) were unpersisted and are now bind-mounted from
  `@PERSIST`; both were pre-seeded before activation, see §5.
- **Irreplaceable, still open:** `.config/VSCodium` 84M · `.config/nrfconnect` 256M +
  `.nrfconnect-apps` 136M (re-pairable) · `.thunderbird` 191M · `.librewolf` 231M (only the two subdirs
  are declared)
- **Arguable:** `.omo` 354M (plan/evidence store) · `.local/share/terminal-browser` 332M ·
  `.pi-lens` 87M · `.opencode` 55M
- **Regenerable caches — deliberately not persisted:** `.local/share/containers` 12.1G · `.bun` 1.96G ·
  `.config/chromium-headless` 1.67G · `vm-boot-img` 1.62G · `.npm` 931M · `.cargo` 425M ·
  `.local/share/uv` 110M · `.nix-portable` 220M · `.local/share/Grayjay` 547M · `.local/share/krita` 92M ·
  `.var` 10M (flatpak re-installs)

## 7. sops identity layout — two keys, both persisted since 2026-10-03

1. `~/.config/sops/age/keys.txt` (184B, `0600`) → `age1vety9ul6…` = `*admin_home_m` in `.sops.yaml`.
   The CLI/sops-nix identity: `home-manager/sops.nix:10-11,34-35`, persisted as a file at `:57-63`.
   Without it, `:39-41` falls back to `gnupg.home` and `:46-48` force-disables GPG.
2. `~/.config/sops-mcp-age-key.txt` (189B, `0600`) → `age1e7cxv78jq…`, hardcoded as
   `sopsMcpAgePublicKey` in `home-manager/opencode.nix:6`, injected into the MCP env at `:260-262` and into
   `home.sessionVariables` at `:44`. Persisted as a file at `home-manager/sops.nix:57-72`; the live path is
   a bind mount from `@PERSIST/home/inti/.config/` (mode `0600`, `age-keygen -y` verified to match
   `opencode.nix:6`).

sops-mcp 0.10.1 reads the private key from the `SOPS_AGE_KEY` **env var**
(`site-packages/sops_mcp/server.py:345,368`), never a file path. The repo deliberately keeps it out of Nix
(`opencode.nix:254-255`), so this file is a human escrow copy exported by hand for rotate/add tools. It is
not a recipient in `.sops.yaml`, so it currently decrypts nothing — losing it is recoverable, but only by
regenerating a keypair *and* rebuilding to change the public key.

`.sops.yaml` is fail-closed: exact-path `creation_rules` only, no catch-all `path_regex`, so a new secrets
file matches no rule and `sops encrypt` fails until a rule is added. `admin_yubikey` (PGP), `admin_root`,
`admin_home_m`, `server_stellar`, plus three orphan luna/saturn keys that must never be granted new paths.

## 8. Landmines

- **`allowOther` throws.** `nix eval …environment.persistence` (whole attrset) dies with *"The option
  `allowOther` can no longer be used since it's been removed"* — an upstream tombstone, **not** a repo bug
  (`grep -rn allowOther` over the repo including ignored files: zero hits; the toplevel builds fine). Map
  attribute-wise instead.
- **First-adoption trap** (`home-manager/agent-manager.nix:13-15`): home-manager's bind mounts land *after*
  `linkGeneration`, so the first rebuild with a *new* persist entry shows an empty dir at the live path.
  Always pre-seed `/persist/home/inti/<path>` with existing content before activating.
- **`toString ./.` inside `--expr` copies the tree and dies** on `.codegraph/daemon.sock`
  ("unsupported type"). Use the `.#attr` installable form.
- `btrfs subvolume list` needs root; use `findmnt`/`mount`. `file(1)` is not installed.
- `sudo -n true` is not a valid sudo probe — only the `nixos-rebuild-agent` NOPASSWD rule exists.
- **Agent shells are in a user namespace** (2026-11-13, live-proven): root-owned files all stat as
  `65534:65534` (overflow uid) from an agent shell, and setuid bits are *ignored for unmapped owners* —
  so every `sudo` from a shell tool fails with "debe ser propiedad del uid 0" even though the wrappers
  and sudoers rule are healthy. inti is not in `wheel` and the polkit `manage-units` rule is wheel-only,
  so there is no other direct escalation. Sanctioned rebuild trigger from an agent shell:
  `XDG_RUNTIME_DIR=/run/user/1000 systemd-run --user --collect --unit=manual-rebuild-trigger \
  --setenv=PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin \
  /etc/profiles/per-user/inti/bin/lock-rebuild.sh` (the user manager runs outside the namespace,
  `lock-rebuild.sh` is the flock + exact-argv wrapper). Read-only watching from the shell works:
  `systemctl is-active/show`, `readlink /run/current-system`, `ollama.service` transitions.
- Rebuild progress (2026-11-13): `nixos-rebuild-agent` streams an approximate phase
  (`phase=… pct=… started=… at=… detail=…`, atomic single line) to
  `/run/nixos-rebuild-agent/phase` — `nixos-rebuild-phase` reads it,
  `systemctl show -p StatusText nixos-rebuild-agent` mirrors it, and
  `journalctl -u nixos-rebuild-agent | grep 'rebuild phase:'` is the timeline. Marker
  wording is tied to nix 2.34 / rust switch-to-configuration / nixos-rebuild-ng; after
  a nixpkgs bump re-run `tests/nixos-rebuild-agent-phase/run-tests.sh`.

## 9. Regenerating this map

```bash
cd /home/inti/my-little-flake
# directories: attribute-wise, because of the allowOther tombstone
nix eval --json '.#nixosConfigurations.stellar.config.environment.persistence."/persist".directories' \
  --apply 'builtins.map (d: d.directory)'
nix eval --json '.#nixosConfigurations.stellar.config.home-manager.users.inti.home.persistence."/persist".directories' \
  --apply 'builtins.map (d: d.directory)'
# files: no tombstone, plain --json
nix eval --json '.#nixosConfigurations.stellar.config.environment.persistence."/persist".files'
nix eval --json '.#nixosConfigurations.stellar.config.home-manager.users.inti.home.persistence."/persist".files'

# live state
findmnt -T /home/inti/my-little-flake -o TARGET,SOURCE -n
ls -A /persist/home/inti
```
