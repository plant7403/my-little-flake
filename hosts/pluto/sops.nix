# pluto sops wiring — mirrors hosts/stellar/sops.nix defaults, minus the
# stellar-only secrets (oplire/exa templates live in stellar's file).
#
# Owner setup (one time, on the Pi after first boot):
#   1. `ssh-keyscan` the Pi host key, or read /etc/ssh/ssh_host_ed25519_key.pub
#   2. add it as an age recipient in .sops.yaml for secrets/pluto/secrets.yaml
#   3. `sops secrets/pluto/secrets.yaml` — set at least:
#        users: { inti: { password: <openssl rand -base64 32> } }
#      (users/inti/password in ../common/users/inti.nix reads
#      secrets/common.yaml by default; override its sopsFile here if you
#      want a pluto-local password instead.)
# Until then, SSH-key login as inti works; password login does not.
{ ... }:
{
  sops.defaultSopsFile = ../../secrets/pluto/secrets.yaml;
  # No impermanence on pluto yet: host keys live at /etc/ssh, not /persist.
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.age.generateKey = true;
  sops.age.keyFile = "/var/lib/sops-nix/keys.txt";
}
