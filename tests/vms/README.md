# tests/vms — tiered test VMs (connected to stellar, never copies)

All VMs import stellar's REAL config files and override only what is
physically impossible in QEMU (disk device, test keys, iron bits) via a
VM-layer `lib.mkForce`. Rule: any stellar edit must either pass these VMs
or visibly break them (`check-connected.sh`, Todo 7, pending).

## What each VM proves

- `vm-boot` (this file's focus): real `hosts/stellar/disk-config.nix`
  (GPT + ESP + LUKS2 + 9 btrfs subvolumes + 16G swapfile) partitions,
  formats, and boots unattended with a TEST key; `/persist /home /var/log`
  mount. Built as a **disko IMAGE** because plain `build-vm` never executes
  disko partitioning. (Todo 3, done.)
- `vm-desktop`: minimal niri/noctalia session starts (same greeter).
  (Todo 5 — runbook lands there.)
- `vm-full`: safe-subset stellar services stay green incl. desktop probes.
  (Todo 6 — runbook lands there.)

## vm-boot: resolved image-build invocation (verbatim, Todo 3 spike)

Attribute confirmed against the PINNED disko (`diskoImagesScript` +
`diskoImages` both present in
`nixosConfigurations.vm-boot.config.system.build`; `diskoImages` rejected —
in-store image has "no secure way to embed secrets", so the format-time
`passwordFile` could never exist inside the sandboxed builder).

Step 0 — provision the build-time key (OUTSIDE git, mode 0600; the payload
is the fake passphrase in `test-secrets.enc.yaml`, decryptable with the
throwaway `test-age-key.txt` — never a real secret):

```sh
export SOPS_AGE_KEY="$(cat tests/vms/test-age-key.txt)"
sops decrypt --extract '["encryption"]["stellar"]' tests/vms/test-secrets.enc.yaml \
  > /tmp/vm-boot-luks.key && chmod 0600 /tmp/vm-boot-luks.key
unset SOPS_AGE_KEY
```

Step 1 — build the image script (repo root; out-link outside the tree so
`result` never dirties the worktree):

```sh
mkdir -p /tmp/vm-boot-img
WITH_VMS=1 nix build --impure .#nixosConfigurations.vm-boot.config.system.build.diskoImagesScript \
  --out-link /tmp/vm-boot-img/disko-build-script
# NOTE: WITH_VMS=1 + --impure are BOTH required: flake.nix gates
# nixosConfigurations VMs on builtins.getEnv "WITH_VMS"=="1", and pure eval
# makes getEnv return "". Same applies to VM_BOOT_LUKS_KEY (boot.nix).
```

Step 2 — run it OUTSIDE the tree (`$PWD/vm-boot.qcow2` is the artifact;
`--pre-format-files` plants the key bytes at the exact `passwordFile` path
`/run/secrets/encryption/stellar` before disko formats):

```sh
cd /tmp/vm-boot-img
env -u LD_LIBRARY_PATH ./disko-build-script --build-memory 4096 \
  --pre-format-files /tmp/vm-boot-luks.key /run/secrets/encryption/stellar
```

> Build-host gotcha (stellar, 2026-09-16): the login shell exports
> `LD_LIBRARY_PATH=<...pipewire-jack/lib>` for host JACK audio. The image
> builder's QEMU (from the pinned 25.05 `nixpkgs-vmbuilder`, glibc 2.40)
> inherits it and dlopens the CURRENT unstable libjack, aborting with
> ``version `GLIBC_ABI_GNU2_TLS' not found``. `env -u LD_LIBRARY_PATH` is
> REQUIRED on this host. No sudo needed (`/dev/kvm` is world-accessible).

Step 3 — boot headless (resolve `$OVMF_FW` from nixpkgs, e.g.
`$(nix build --print-out-paths --no-link nixpkgs#OVMF.fd)/FV/OVMF.fd`):

```sh
qemu-system-x86_64 -enable-kvm -m 4096 -smp 4 -cpu max \
  -drive if=pflash,format=raw,readonly=on,file=$OVMF_FW \
  -drive if=pflash,format=raw,file=$EFIVARS \
  -drive if=virtio,format=qcow2,file=vm-boot.qcow2 \
  -netdev user,id=net0,hostfwd=tcp::2222-:22 \
  -device virtio-net-pci,netdev=net0 \
  -nographic -serial mon:stdio 2>&1 | tee serial.log
```

Acceptance probes (guest user `inti`, test password per `common.nix`):

```sh
ssh -p 2222 inti@localhost 'cryptsetup status nvme-crypt'   # want: type: LUKS2
ssh -p 2222 inti@localhost 'findmnt -no TARGET /persist /home /var/log'
ssh -p 2222 inti@localhost 'lsblk -no NAME,SIZE /dev/vda'   # want: vda1 + vda2
```

Wrong-key test (once per image): rebuild the image with garbage key bytes
at `/tmp/vm-boot-luks.key`, boot, assert the serial log shows a
`cryptsetup`/`Passphrase` prompt (not a hang) within 120s, then destroy.
Evidence: pending — run per above, save as `.omo/evidence/tiered-test-vms/task-3-wrongkey.txt`.

## build-vm run recipe (all `run-vm` guests: usb, tty)

Build (repo root; out-link outside the tree so `result` never dirties it):

```sh
mkdir -p /tmp/vm-<name> && nix build .#vm-<name>-vm --out-link /tmp/vm-<name>/run-vm
```

Launch with a second NIC (avoids clashing with the default user-net
10.0.2.0/24 AND with sibling VMs — each guest gets its own subnet + host
SSH port):

```sh
cd /tmp/vm-<name> && setsid bash run-vm/bin/run-vm-<name>-vm \
  -netdev user,id=user.1,net=<subnet>,hostfwd=tcp::<port>-:22 \
  -device virtio-net-pci,netdev=user.1
```

| Guest        | SSH port | Second-NIC subnet |
| ------------ | -------- | ----------------- |
| vm-boot      | 2222     | (single NIC)      |
| vm-usb       | 2225     | 10.0.6.0/24       |
| vm-pluto     | 3370     | (libvirt/direct qemu, see pluto.nix) |
| vm-warp-rotator | 2228  | 10.0.8.0/24       |

Then: `ssh -p <port> inti@localhost` (password `vm-test` per `common.nix`).

Reboot recipe: match the QEMU process by EXACT pid+cmdline (`-name
vm-<name>` in argv), `kill <pid>` (graceful, ~40s — never `pkill -f`,
never `-9` unless hung), relaunch detached via `setsid` as above. A reboot
kills every host `ssh -L` tunnel into that guest — recreate each one after.

Headless SSH/tunnel auth (no TTY): extract the test password at runtime and
feed it via SSH_ASKPASS (shred the helper after use):

```sh
PASS="$(awk -F'"' '/initialPassword =/ {print $2; exit}' tests/vms/common.nix)"
printf '#!/bin/sh\necho "%s"\n' "$PASS" > /tmp/askpass-$$ && chmod 0700 /tmp/askpass-$$
env DISPLAY=:0 SSH_ASKPASS=/tmp/askpass-$$ SSH_ASKPASS_REQUIRE=force \
  setsid ssh -f -N -o PubkeyAuthentication=no \
  -o PreferredAuthentications=keyboard-interactive,password \
  -o NumberOfPasswordPrompts=1 -L <hostport>:127.0.0.1:<guestport> \
  -p <port> inti@localhost
shred -u /tmp/askpass-$$
```

> `awk -F'"' '/initialPassword =/` (with `=`) is load-bearing: a bare
> `/initialPassword/` match hits a COMMENT line first and yields an empty
> password. `PubkeyAuthentication=no` is required — pubkey attempts burn
> the retry budget ("Too many authentication failures") before the
> password prompt.

USB passthrough (vm-usb): pin vendor/product as `0x`-prefixed hex
let-bindings (re-enumeration breaks hash/port pinning), plug the stick in
BEFORE starting QEMU (match happens at startup; absent device still boots
fine), then reboot the guest to attach.

Eval gotchas (all guests):

- `nix eval .#...` is git-aware: NEW files referenced by the flake must be
  `git add`ed or evaluation cannot see them. Never `builtins.getFlake`
  on an absolute path (copies `.codegraph/daemon.sock` and fails).
- A sibling lane's untracked file can break YOUR eval: stage it for eval
  only (`git add <sibling-file>`), then `git restore --staged` before
  committing — and always commit with an explicit pathspec of your own files.
- `virtualisation.vmVariant` is a full machine submodule, not flat keys:
  guest resources nest as `vmVariant.virtualisation.{memorySize,cores,
  diskSize,graphics,qemu.options}`. `qemu.options` appends raw QEMU argv.

## Test-only key material (mode 0600, documented test-only)

- `tests/vms/test-age-key.txt` — throwaway age identity (`age-keygen`),
  decrypts NOTHING but `test-secrets.enc.yaml`.
- `tests/vms/test-secrets.enc.yaml` — single fake passphrase
  (`encryption.stellar`). NEVER point this key at real secret files; real
  host secrets live under `secrets/` (sops) and `secretdir/` (git-crypt).
- `/tmp/vm-boot-luks.key` — build-time plaintext copy, OUTSIDE git,
  shredded after use. No production secret bytes in the repo (test-only
  key material above IS tracked by design).

## Connectedness rule (all VMs)

Import stellar files, override at the VM layer with `lib.mkForce`, consume
secret paths via `config.sops.secrets."<name>".path` (never hardcode
`/run/secrets`). Never import `hardware-configuration.nix`, the
SecureBoot/TPM disk-unlock helpers, or real secrets. (Desktop/full
allowlist tables land in Todo 8.)
