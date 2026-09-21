# This Host Stack (stellar) — direct doc routing

This flake (`/home/inti/my-little-flake`, worktree `saracens-fork`) is a NixOS
flake for host `stellar` (x86_64-linux, single user `inti`, xonsh primary
shell). When a question is about anything below, go **directly** to the listed
canonical docs + option path instead of the generic references. Local file refs
are relative to the repo root.

Conventions: `flake.nix:<input>` = flake input; `modules/<m>.enable` = custom
module flag consumed in `hosts/stellar/configuration.nix`.

## Flake inputs → docs

| Input | Repo | Canonical docs | Notes |
|---|---|---|---|
| nixpkgs / nixpkgs-unstable | `github:NixOS/nixpkgs` | https://nixos.org/manual/nixos/stable/ · https://search.nixos.org/options | `nixos-unstable`; `unstablePkgs` via `overlays/unstable-packages` |
| nixos-hardware | `github:NixOS/nixos-hardware` | https://github.com/NixOS/nixos-hardware/blob/master/README.md | `common-pc-laptop`, `common-pc-ssd`; does NOT follow nixpkgs; `lib.mkDefault` throughout |
| home-manager | `github:nix-community/home-manager` | https://nix-community.github.io/home-manager/options.html | follows nixpkgs; variant selected by `modules.frameworks.homeManager.variant` (`stellar.nix` → imports `home.nix`) |
| stylix | `github:danth/stylix` | https://nix-community.github.io/stylix/ · https://wiki.nixos.org/wiki/Stylix | `stylix.enable`, `stylix.base16Scheme`, `stylix.targets.<name>.enable` (`modules/nixos/stylix.nix`). Pitfall: `followSystem` + home `metheme` = two truths; ghostty+stylix double transparency risks GPU stall (beads `7e0`, `7vu`) |
| impermanence | `github:nix-community/impermanence` | https://github.com/nix-community/impermanence/blob/master/README.org · https://wiki.nixos.org/wiki/Impermanence | `environment.persistence."/persist"`, `home.persistence."/persist"`; btrfs rollback (`modules/nixos/impermanence.nix`). Always add new stateful dirs/files there |
| lanzaboote | `github:nix-community/lanzaboote` (pinned `v1.1.0`) | https://nix-community.github.io/lanzaboote/ | `boot.lanzaboote.*` (pkiBundle `/var/lib/sbctl`, measuredBoot PCRs 0/4/7); systemd-boot force-disabled; `pkgs.sbctl` in systemPackages (`flake.nix` outputs) |
| disko | `github:nix-community/disko` | https://github.com/nix-community/disko/blob/master/docs/INDEX.md | `disko.devices.*`; LUKS secret `encryption/stellar` (`hosts/stellar/disk-config.nix`) |
| sops-nix | `github:mic92/sops-nix` | https://github.com/mic92/sops-nix | `sops.defaultSopsFile`, `sops.age.*`, `sops.secrets.<name>.*`; NixOS module in `flake.nix`, HM module in `modules/nixos/system/frameworks.nix`. Pitfall: `.sops.yaml` over-wide recipients + orphan luna/saturn keys (beads `bre`) |
| niri | `github:epireyn/niri-flake` (fork of sodiboo) | https://github.com/epireyn/niri-flake/blob/main/docs.md | `programs.niri.*`; binary cache `niri-epireyn`. Pitfall: Mod+Ctrl+1..9 binds collapsed to `move-column-to-workspace-down`, `config.kdl` drift (beads `zad`) |
| noctalia / noctalia-greeter | `github:noctalia-dev/noctalia` (+ `/cachix`) | https://noctalia.dev/ · https://github.com/noctalia-dev/noctalia-docs | `programs.noctalia.*`, `services.displayManager.noctalia-greeter.*` (greetd greeter); `modifications` overlay patches noctalia border color |
| nvf | `github:notashelf/nvf` | https://nvf.notashelf.dev/ | `programs.nvf.settings.vim.*` (alias `programs.neovim-flake`) |
| musnix | `github:musnix/musnix` | https://github.com/musnix/musnix/blob/master/README.md | `musnix.enable`, `musnix.kernel.realtime`, `musnix.rtirq.*`; x86_64-linux only; currently commented out in `flake.nix` |
| crane | `github:ipetkov/crane` | https://github.com/ipetkov/crane | `crane.mkLib pkgs` → `craneLib.buildPackage` + `buildDepsOnly` (`cargoArtifacts`); used by `pkgs/aoe` |
| rust-overlay | `https://github.com/oxalica/rust-overlay` | https://github.com/oxalica/rust-overlay | `pkgs.rust-bin.<channel>.latest.*`; pair with crane/`buildRustPackage` |
| nix-ld | `github:Mic92/nix-ld` | https://nixos.wiki/wiki/Nix-ld | Built into nixpkgs: `programs.nix-ld.enable`, `programs.nix-ld.libraries` (`hosts/common/nix_ld.nix`, large lib list) |
| chaotic-nyx | `github:chaotic-cx/nyx` (`nyxpkgs-unstable`) | https://www.nyx.chaotic.cx/ | `chaotic.nyx.cache.enable`, `chaotic.mesa-git.enable`; `chaotic.nixosModules.default` in `flake.nix` |
| pinpam | `github:razelighter777/pinpam` | https://github.com/RazeLighter777/pinpam#readme | `security.pinpam.*` (TPM2-backed PAM; `security.pinpam.auth.enable` on stellar) |
| direnv-instant | `github:Mic92/direnv-instant` | https://github.com/Mic92/direnv-instant | `programs.direnv-instant` (`home-manager/core/direnv.nix:11`) alongside `programs.direnv` + `nix-direnv` |
| firefox-addons | `gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons` | https://nur.nix-community.org/repos/rycee/ | `nur.repos.rycee.firefox-addons.<name>` → `programs.firefox.profiles.<name>.extensions` |
| workmux | `github:raine/workmux` | https://raine.github.io/workmux/ | Package only (`overlays/additions`); `xdg.configFile."workmux/config.yaml"` |
| cheatbind | `github:Xhelliom/cheatbind` | https://github.com/Xhelliom/cheatbind#readme | Package only; GTK4 + layer-shell; early-stage |
| systems | `github:nix-systems/default` | https://github.com/nix-systems/nix-systems | No options — pure system-list utility consumed in `flake.nix` outputs |
| Commented out | `deploy-rs`, `nix-cachyos-kernel`, `nixos-facter-modules` | Upstream READMEs | deploy node config still in `flake.nix`; facter modules upstreamed to nixpkgs (`hardware.facter.reportPath`) |

## NixOS services on stellar → option paths

Reverse proxy/auth: `services.nginx.*` (`modules/nixos/nginx.nix`, Authelia
`auth_request`, ACME/Cloudflare DNS-01, secret `cloudflare/cf-dns.env`) ·
`services.authelia.instances.*` (2FA/WebAuthn/TOTP).
VPN/mesh: `services.tailscale.*` (`modules/nixos/tailscale.nix`, Headscale
login-server) · `services.yggdrasil.*` (off; `modules/nixos/yggdrasil.nix`).
Media: `services.transmission.*` (`modules/nixos/transmission.nix`, Flood UI)
· `services.pipewire.*` + `services.pipewire.wireplumber.*`
(`modules/nixos/sound.nix`, 48kHz low-latency).
Observability (`hosts/stellar/services/`): `services.grafana.*`
(`grafana-dash.nix`, `127.0.0.1:2345`, secret `metrics/grafana`) ·
`services.victoriametrics.*` (`grafana-metrics.nix`, :8428) ·
`services.victorialogs.*` (`grafana-logs.nix`, :9428, 14d retention) ·
`services.journald.upload.*` → VictoriaLogs ·
`services.prometheus.exporters.node.*` (:9100).
Auth/hardware: `services.fprintd.*` (TOD + `synatudor` driver, starts at boot;
custom `pkgs/libfprint-2-tod1-synatudor`, `pkgs/synatudor`, `pkgs/hellish`) ·
`services.pcscd` + `programs.gnupg.agent` (`modules/nixos/yubikey.nix`) ·
`services.fwupd`, `services.hardware.bolt`, `services.iptsd`,
`services.xserver.wacom.*`.
Performance/storage (`modules/nixos/system/hardware.nix`,
`hosts/stellar/configuration.nix`): `services.thermald`, `services.scx.*`
(`scx_lavd --autopower`), `services.irqbalance`, `services.earlyoom`,
`services.btrfs.autoScrub`, `services.beesd.filesystems.*`,
`services.snapper.*`, `services.smartd`, `services.fstrim`,
`services.udisks2`, `services.devmon`, `services.gvfs`.
Net/DNS: `services.stubby.*` (DoT, Quad9) · `services.cloudflare-warp.*` ·
`virtualisation.podman.*` (`hosts/common/virtualization.nix`, docker compat) ·
`services.locate`, `services.logrotate`, `services.logind`, `services.libinput`,
`services.tumbler`, `services.udev`, `services.dbus`.
Custom daemons: `systemd.services.oplire-daemon` (`modules/nixos/oplire.nix`,
Anthropic-proxy bridge; catalog staleness beads `iqy`; health = POST
`:8080/v1/messages` PONG — GET `/v1/models` 200 is a static fallback, beads `u0sl`) ·
`services.passless-agent` + `services.nixos-rebuild-agent`
(`modules/nixos/passless.nix`, FIDO2 `backend="tpm"`; crash-loop/safe.directory
beads `6sb`, `fpe`, `29z`) · `systemd.services.sops-hack`
(`hosts/stellar/sops.nix`).
Common: `services.dashy` + `security.acme` (`hosts/common/dashy.nix`) ·
`services.gitea-actions-runner.instances.*` (off;
`hosts/common/forgejo-runner.nix`).
Desktop (`modules/nixos/gnome.nix`): `programs.niri`,
`programs.noctalia`, `services.displayManager.noctalia-greeter`, `programs.dconf`,
`programs.kdeconnect`, `programs.seahorse`, `programs.gnome-disks`,
`programs.xwayland`; `services.ollama` + `services.llama-cpp` (mkDefault false).

## Home-Manager programs/services → option paths

Shell/prompt (`home-manager/core/`, `home-manager/programs.nix`):
`programs.bash`, `programs.zsh` (oh-my-zsh + plugins), `programs.fish`
(enable only), `programs.starship` (**commented out**), `programs.readline`,
`programs.carapace` (via NixOS xonsh module), `programs.xonsh` is NixOS-level
(`modules/nixos/xonsh.nix`, xontribs incl. source-built `xontrib-fzf-completions`
— entry group must be `xonsh.xontribs`; see AGENTS.md template).
Dev: `programs.git` (+lfs, sops credential helper) · `programs.gitui` ·
`programs.ssh` (matchBlocks) · `programs.gpg` + `services.gpg-agent`
(scdaemon/YubiKey) · `programs.direnv` + `nix-direnv` + `direnv-instant` ·
`programs.radicle` + `services.radicle` · `programs.zed-editor` ·
`programs.opencode` (see below).
Desktop (`home-manager/desktop/`, `home-manager/stellar.nix`):
`programs.niri` (full Wayland config) · `programs.noctalia` ·
`programs.alacritty` · `programs.ghostty` (alpha-blending/display-p3 GPU-stall
pitfall, beads `7vu`) · `programs.fuzzel` · `services.mako` ·
`services.udiskie` · `services.wluma` · `services.easyeffects` ·
`services.kdeconnect` · `programs.chromium` (`package = pkgs.brave-origin`) ·
`programs.firefox` + `programs.librewolf` (both enabled — pick one, beads
`yic`) · `programs.firefoxpwa` · `programs.obsidian` · `programs.freetube` ·
`programs.element-desktop` · `programs.keepassxc` · `programs.rbw` ·
`programs.thunderbird` · `programs.sftpman` · `services.git-sync` (off).

## Custom packages (`pkgs/`) → builder pattern

`aoe` = crane (`craneLib.buildPackage` + `buildDepsOnly`) · `oplire`,
`passless` = `rustPlatform.buildRustPackage` (cargoHash/cargoLock — never leave
`sha256-AAAA…`; use `nurl` + `nix build .#<pkg> | grep got:`; `git add` new
files before `nix flake check`) · `beadstui` = `buildGoModule` ·
`beads-dashboard`, `deskmat` = `buildPythonApplication` · `bitwig-5.2/6`
(`stdenv.mkDerivation` + dpkg/autoPatchelf) · `hellish`,
`libfprint-2-tod1-synatudor`, `mlx42`, `synatudor` = `stdenv.mkDerivation`
(meson/cmake; synatudor extracts Windows DLLs via innoextract) · `fs-diff` =
`stdenv.mkDerivation` · `nh-eval-profile` = `writeShellApplication`.
Wired via `pkgs/default.nix` + `overlays/additions`; `modifications` carries
the noctalia border patch; `unstable-packages` exposes `pkgs.unstablePkgs`;
`no-dochecks` disables doCheck for gtksourceview; `wp4nix` provides
wordpressPackages. Build any with `nix build .#<name>`.

## Opencode wiring (this skill's own delivery)

Skill body is inline at `home-manager/opencode.nix:92-227`
(`programs.opencode.skills.nixos`); this file you are reading ships via
`xdg.configFile."opencode/skills/nixos/references"` (`opencode.nix:230-233` ←
`home-manager/opencode/nixos-skill/references/`). Never edit `~/.config`
directly — it is a nix-store symlink; edit the repo sources and rebuild.
`oh-my-openagent.jsonc` ships from `home-manager/opencode/oh-my-openagent.jsonc`
(sisyphus/oracle/prometheus/hephaestus `muse-spark-1.3-contributor-free`;
librarian/explore `big-pickle`). Role models migrated from the
retired slim config (removed 2026-09-19 — oh-my-openagent@4.19.4 discovery
never loaded the slim filename).
Plugins (15): simple-notify, direnv, tokenscope, snip, log-sanitizer, ignore,
autotitle, handoff, session-switch, subtask2 (`replace_generic=true`),
plan-manager, beads, opentmux, oh-my-openagent@4.19.4, agents-sidebar,
plugin-otel; TUI plugin `./herdr-tui-session.js`. MCPs: `mcp-nixos`
(`["mcp-nixos"]`), `context7` (npx @upstash/context7-mcp), `grafana` (uvx
mcp-grafana, `GRAFANA_URL=http://localhost:2345`).
Pitfall: Grafana SA token hardcoded in `opencode.nix` — must move to env ref +
rotate (beads `4d1`, P0).

## Skill's own rules (from repo AGENTS.md — apply when answering)

Rebuild: `sudo nixos-rebuild switch --flake /home/inti/my-little-flake`
(FIDO/pinpam sudo) or `nh os switch` (`NH_NO_CHECKS=true`; flake path
hardcoded — breaks if repo moves). Format: `nix fmt` (nixfmt-tree).
Impermanence: new stateful paths go to `environment.persistence."/persist"` or
`home.persistence."/persist"` (`modules/nixos/impermanence.nix` pattern).
VCS: git + git-crypt; radicle mirror via `git push rad main`.

## Live fetching per upstream

- nixpkgs options: https://search.nixos.org/options · home-manager:
  https://nix-community.github.io/home-manager/options.html
- Raw READMEs/docs: `https://raw.githubusercontent.com/<owner>/<repo>/master/README.md`
  (stylix book, lanzaboote book, noctalia docs, nvf manual, crane, disko docs/
  INDEX.md, chaotic-nyx site, pinpam, direnv-instant, workmux site).
- mcp-nixos MCP (`["mcp-nixos"]`) answers live package/option/channel queries —
  prefer it over training-data guesses; training lags nixpkgs by months.
