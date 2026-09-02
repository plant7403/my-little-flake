{
  config,
  lib,
  pkgs,
  ...
}:
/*
  let
  mkSystemdOrdering =
      units: mount:
      lib.concatMapAttrs (name: _: {
        ${name}.unitConfig.RequiresMountsFor = mount;
      }) (lib.genAttrs units (name: name));
  in
*/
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

  #system.etc.overlay.enable = true;
  #system.etc.overlay.mutable = true;
  services.userborn = {
    enable = true;
    passwordFilesLocation = "/persist/etc";
  };

  # userborn bind-mounts subids RO into /etc (newuidmap rejects symlinks) - Nix's setup-etc must not try to overwrite them.
  environment.etc."subuid".enable = lib.mkForce false;
  environment.etc."subgid".enable = lib.mkForce false;

  /*
    system.activationScripts.setupSecrets.text = ''
      "/var/lib/secrets"
    '';
  */

  services.resolved.settings.Resolve = {
    DNS = "9.9.9.9";
  };

  # networking.supplicant = {
  #   "wlp0s20f3" = {
  #     userControlled = {
  #       enable = true;
  #       group = "wpa_supplicant";
  #     };
  #     extraConf = ''
  #       ap_scan=1
  #       p2p_disabled=1
  #     '';
  #     configFile = {
  #       writable = true;
  #       path = "/var/lib/wpa_supplicant/imperative.conf";
  #     };
  #   };
  # };
  environment.persistence."/persist" = {
    /*
      systemd.services = mkSystemdOrdering [
        "sops-install-secrets-for-users"
        "sops-install-secrets"
      ] "/var/lib/secrets";
    */

    directories = [
      # config.services.userborn.passwordFilesLocation
      #"/etc/wpa_supplicant"
      #"/var/lib/secrets"
    ];
    #++ lib.optional (config.system.etc.overlay.mutable && !config.services.userborn.static) [ "/etc" ];
  };
  # fileSystems."/var/lib/secrets".neededForBoot = lib.mkForce true;
}
