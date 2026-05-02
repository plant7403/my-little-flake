{ config, lib, ... }:
let
  mkSystemdOrdering =
    units: mount:
    lib.concatMapAttrs (name: _: {
      ${name}.unitConfig.RequiresMountsFor = mount;
    }) (lib.genAttrs units (name: name));
in
{
  /*
    sops = {
      defaultSopsFormat = "yaml";
      age = {
        keyFile = "/var/lib/secrets/master_host_key";
        generateKey = true;
      };
    };
  */
  systemd.services = mkSystemdOrdering [
    "sops-install-secrets-for-users"
    "sops-install-secrets"
  ] "/var/lib/secrets";
  preservation.preserveAt.${config.persistence.disk}.directories =
    lib.optional config.persistence.enable
      {
        directory = "/var/lib/secrets";
        mode = "0600";
        inInitrd = true;
      };

  preservation.preserveAt.${config.persistence.disk}.directories =
    lib.optional config.persistence.enable
      {
        directory = "/var/lib/secrets";
        mode = "0600";
        inInitrd = true;
      };
}
