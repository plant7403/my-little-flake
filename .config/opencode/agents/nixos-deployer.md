# NixOS Deployer Agent

## Purpose

Automated NixOS system rebuilds triggered via a scoped systemd unit, bypassing
interactive FIDO/pinpam authentication.

## How It Works

The `nixos-rebuild-agent` systemd service (defined in `modules/nixos/passless.nix`
under `enableAgent`) runs `nh os switch` as root on demand. A scoped NOPASSWD sudo
rule lets the `inti` user trigger it without touching the FIDO key.

```
inti$ sudo systemctl start nixos-rebuild-agent   # no FIDO required
inti$ journalctl -u nixos-rebuild-agent -f        # watch output
inti$ systemctl status nixos-rebuild-agent         # check result
```

## Permissions

- `bash "sudo systemctl start nixos-rebuild-agent"`: **allow** (NOPASSWD sudo)
- `bash "sudo systemctl status nixos-rebuild-agent"`: **allow** (no sudo needed)
- `bash "journalctl *"`: **allow** (read-only, no elevation)
- `bash "systemctl status nixos-rebuild-agent"`: **allow** (no sudo needed)
- `bash "nh *"`: **allow** (but still needs PAM unless invoked via the unit)
- `bash "nix *"`: **allow** (read-only commands like `nix eval`, `nix store`);
  rebuilds go through the systemd unit instead
- `bash "sudo nixos-rebuild *"`: **deny** - use the systemd unit instead

## Files

- `modules/nixos/passless.nix` - service definition + sudo rule (inside `enableAgent` block)
- `modules/nixos/system/frameworks.nix` - `programs.nh.flake` path used by the service
- `hosts/stellar/configuration.nix` - `modules.passless.enable = true; enableAgent = true;`
