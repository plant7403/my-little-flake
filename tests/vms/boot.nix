# vm-boot — connected boot/filesystem test VM (tiered-test-vms Todo 3).
#
# TEST-ONLY material: the LUKS test key is the fake passphrase inside
# tests/vms/test-secrets.enc.yaml (decryptable with the throwaway
# tests/vms/test-age-key.txt). No real secret is referenced anywhere here.
#
# MECHANISM (why a disko IMAGE, not build-vm): plain build-vm never executes
# disko partitioning. So vm-boot is built as a disko image
# (`disko.imageBuilder`, `imageFormat = "qcow2"`) and booted directly in
# QEMU (full recipe in .omo/evidence/tiered-test-vms/task-3-spike.txt):
#   WITH_VMS=1 nix build --impure .#nixosConfigurations.vm-boot.config.system.build.diskoImagesScript
#   ./result --build-memory 4096 \
#     --pre-format-files /tmp/vm-boot-luks.key /run/secrets/encryption/stellar
# (no sudo: /dev/kvm is world-accessible; run OUTSIDE the tree, e.g.
# /tmp/vm-boot-img, so $PWD/vm-boot.qcow2 never dirties the worktree.)
#
# Connected layout: imports the REAL ../../hosts/stellar/disk-config.nix
# (GPT + ESP + LUKS + 9 btrfs subvolumes + 16G swapfile) and retargets only
# the VM layer (all overrides lib.mkForce): disk device, image size/name,
# LUKS passwordFile/keyFile, persist-dir masking, smartd/beesd iron bits.
{
  config,
  lib,
  inputs,
  outputs,
  ...
}:
{
  imports = [
    ./common.nix
    ../../hosts/stellar/disk-config.nix
    outputs.nixosModules.impermanence
    outputs.nixosModules.hardware
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "vm-boot";

  # Same enable-shape as stellar; VM values. btrfs subset ONLY (beesd/snapper
  # as stellar sets) — tpm/earlyoom/printing/usbguard stay false (host iron).
  modules.impermanence = {
    enable = true;
    disk = "nvme";
  };
  modules.hardware = {
    btrfs = true;
  };

  # zswap is host iron (modules/nixos/system/hardware.nix sets
  # boot.zswap.enable). The host backs it with the 16G /.swapvol/swapfile,
  # but this VM never declares a swap device — the disko image retarget
  # below drops it — and nixpkgs asserts at EVAL time:
  # "Zswap requires at least one physical swap device to function as a
  # backing store." Off here, matching the other host-only services this
  # VM already force-disables.
  boot.zswap.enable = lib.mkForce false;

  # --- disko IMAGE build (VM layer retarget) ---
  # The builder maps the first disk to /dev/vda on its own, but the INSTALLED
  # system's fileSystems/initrd config must agree — hence the retarget here.
  disko.devices.disk.nvme.device = lib.mkForce "/dev/vda";
  # 16G swapfile + system closure + ESP need headroom; disko default is 2G.
  # qcow2 is sparse, so 32G costs little on the build host.
  disko.devices.disk.nvme.imageSize = lib.mkForce "32G";
  disko.devices.disk.nvme.imageName = lib.mkForce "vm-boot";
  disko.imageBuilder.imageFormat = "qcow2";
  disko.memSize = lib.mkForce 4096;
  # Deterministic low-fd store copy: upstream disko warns parallel cp can
  # exhaust virtiofsd/host fd limits (make-disk-image.nix comment + the
  # copyNixStoreThreads option doc). Auto would scale with guest vCPUs;
  # pin 1 so retries behave identically at any host load.
  disko.imageBuilder.copyNixStoreThreads = lib.mkForce 1;
  # Builder nixpkgs (spike #1-2: pinned disko predates the nixpkgs vmTools
  # break — aggregateModules no longer carries `target', so neither the
  # tree's kernel nor stock unstable can drive the builder; eval-proven).
  # Builder-only (GUEST keeps the tree kernel): 25.05-era set with the old
  # vmTools API. VM-lane-only input; nothing else references it.
  disko.imageBuilder.pkgs = inputs.nixpkgs-vmbuilder.legacyPackages.x86_64-linux;
  disko.imageBuilder.kernelPackages =
    inputs.nixpkgs-vmbuilder.legacyPackages.x86_64-linux.linuxPackages;

  # --- LUKS test-key unlock composition (unattended initrd unlock) ---
  # Format-time key: enables the commented passwordFile in disk-config.nix,
  # pointed at the test-secret path (stable contract from common.nix — never
  # a hardcoded /run/secrets literal). The image-build script plants the key
  # bytes there via --pre-format-files (see header).
  disko.devices.disk.nvme.content.partitions.luks.content.passwordFile =
    lib.mkForce
      config.sops.secrets."encryption/stellar".path;
  # Boot-time key: disko forwards `settings` into
  # boot.initrd.luks.devices.<name>, so keyFile lands in the initrd config.
  disko.devices.disk.nvme.content.partitions.luks.content.settings.keyFile =
    lib.mkForce
      config.sops.secrets."encryption/stellar".path;
  # The initrd needs the key BYTES at build time, but sops-nix materializes
  # secrets only at activation -- so embed a build-time copy: decrypt the test
  # payload once to /tmp/vm-boot-luks.key (mode 0600, OUTSIDE git; command in
  # the spike note) and map it to the initrd path keyFile reads above. Same
  # bytes format the slot and unlock it -- zero LUKS key bytes in the repo
  # (test-only key material tracked under tests/vms/ is documented in
  # tests/vms/README.md; no production secrets).
  #
  # Gated on VM_BOOT_LUKS_KEY. Nix refuses to copy an absolute path into the
  # store during pure evaluation ("access to absolute path ... is forbidden in
  # pure evaluation mode"), and the file is absent in CI anyway -- so the
  # mapping is only declared once a build explicitly asks for it. This was the
  # last remaining `nix flake check` failure; see bd zqki. Build the VM with
  #   WITH_VMS=1 VM_BOOT_LUKS_KEY=1 nix build --impure .#nixosConfigurations.vm-boot.config.system.build.diskoImagesScript
  # after placing the key, per the header recipe.
  # `builtins.path` (not a bare literal) so the key gets COPIED INTO THE STORE
  # and becomes an input of the append-initrd-secrets derivation. A bare
  # `/tmp/...` literal is accepted by `types.nullOr types.path`, but
  # stage-1.nix's appender does `toString source`, which stringifies it into
  # the generated bash with NO store context — so the derivation gets zero
  # inputDrvs and the `cp -a /tmp/vm-boot-luks.key` inside the build sandbox
  # silently finds nothing. Measured: 2156-entry initrd, 0 matches for
  # run/secrets/encryption/stellar, guest would drop to a passphrase prompt.
  # With store context the sandboxed cp reads the REAL copy.
  boot.initrd.secrets = lib.optionalAttrs (builtins.getEnv "VM_BOOT_LUKS_KEY" != "") {
    "${config.sops.secrets."encryption/stellar".path}" = builtins.path {
      path = /tmp/vm-boot-luks.key;
      name = "vm-boot-luks.key";
    };
  };

  # --- Iron-bit masking (VM layer only; each with a why) ---
  # persist list: mirrors the impermanence module verbatim EXCEPT the
  # measured-boot state dir, whose option is defined by the secure-boot
  # module that VMs never import (negative probe: unmasked eval fails with
  # `attribute missing' at modules/nixos/impermanence.nix:51). No rollback
  # service is enabled anywhere here — persist mounts only.
  environment.persistence."/persist".directories = lib.mkForce [
    "/root"
    "/var/lib/nixos"
    "/var/lib/fprint"
    "/var/lib/power-profiles-daemon"
    "/var/lib/systemd/coredump"
    "/var/lib/systemd/rfkill"
    "/var/lib/systemd/timers"
    "/var/lib/sbctl"
    "/var/lib/sops-nix"
    "/var/lib/usbguard"
    "/var/lib/NetworkManager"
    "/var/lib/bluetooth"
    "/var/lib/upower"
    "/var/spool"
    "/srv"
  ];
  # smartd probes a host nvme path that does not exist in QEMU; retarget.
  services.smartd.devices = lib.mkForce [ { device = "/dev/vda"; } ];
  # beesd spec is the HOST root fs UUID — meaningless inside the VM image.
  # "/" is findmnt-valid and names the same dedup target (the btrfs root fs).
  services.beesd.filesystems."root".spec = lib.mkForce "/";

  # --- Headless QA access (acceptance probes run over serial + ssh) ---
  # Serial console: systemd's getty generator auto-spawns serial-getty@ttyS0
  # from this cmdline, and initrd unlock prompts land on the console.
  boot.kernelParams = [ "console=ttyS0,115200n8" ];
  # sshd for the cryptsetup/findmnt/lsblk probes (common.nix already leaves
  # the firewall off for QA; per-VM keeps that posture).
  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = lib.mkDefault true;
  };
}
