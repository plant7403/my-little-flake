# my-little-flake
- Rebuild NixOS via nixos-rebuild-agent; don't run nix eval/flake check separately.
- Dev-env hard rule (system package parity): project flakes use `inputs.nixpkgs.url = "nixpkgs";`; direnv uses `--override-input nixpkgs nixpkgs`; non-flake shell sets `NIX_PATH=nixpkgs=flake:nixpkgs`. System pins registry via `modules/nixos/system/frameworks.nix` (`nix.registry.nixpkgs.flake = inputs.nixpkgs`). Never hardcode github nixpkgs revs in project dev envs.
