# my-little-flake
- Rebuild NixOS via nixos-rebuild-agent; don't run nix eval/flake check separately.
- Dev-env hard rule (system package parity): project flakes use `inputs.nixpkgs.url = "nixpkgs";`; direnv uses `--override-input nixpkgs nixpkgs`; non-flake shell sets `NIX_PATH=nixpkgs=flake:nixpkgs`. System pins registry via `modules/nixos/system/frameworks.nix` (`nix.registry.nixpkgs.flake = inputs.nixpkgs`). Never hardcode github nixpkgs revs in project dev envs.

## Git/jj lanes
New work goes in a git-only lane, never the colocated primary tree: `tools/lane new <name>` → edit/commit with real git (`.githooks` fire) → `tools/lane land <name> <path...>` (ff-only `HEAD:dev`, never forced). See `docs/git-jj-lanes.md`.
Primary-tree ban list (destroy sibling work): `jj edit`/`abandon`/`restore`; `jj op restore`/`op abandon`; `jj undo --allow-cross-workspace`; `git stash`/`checkout --`/`reset`/`restore`. No jj inside lanes; recovery is lane-local on your own `lane/<name>` branch only.
