{ config, ... }:
{
  # Clevis initrd unlock for nvme-crypt (my-little-flake-xr3 T3).
  # The JWE bound to the TPM2 pin is managed via sops (key
  # "encryption/stellar", declared live in disk-config.nix); secretFile is a
  # BUILD-TIME copy into the initrd via boot.initrd.secrets
  # (/etc/clevis/nvme-crypt.jwe). Local builds only: the build host must have
  # /run/secrets decrypted. After any rotation of encryption/stellar, a second
  # rebuild is required to bake the new JWE. The working cryptenroll path
  # (tpm2-device=auto in
  # hardware-configuration.nix crypttabExtraOpts) is untouched and stays the
  # second unlock method; clevis decrypt runs Before= cryptsetup and falls
  # through to the enrolled TPM2 token, then to prompt. FIDO2 decommissioned
  # 2026-09-17 per owner (silent TPM + password fallback, no YubiKey);
  # LUKS FIDO2 slot wipe is an owner-present step (my-little-flake-270).
  boot.initrd.clevis = {
    enable = true;
    useTang = false;
    devices."nvme-crypt".secretFile = config.sops.secrets."encryption/stellar".path;
  };
}
