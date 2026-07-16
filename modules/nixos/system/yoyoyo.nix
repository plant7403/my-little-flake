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

  system.etc.overlay.enable = true;
  system.etc.overlay.mutable = false;
  services.userborn = {
    enable = true;
  };
  # systemd.tmpfiles.settings."some-service" = {
  #   "/var/cache/some-service".d = {
  #     mode = "0750";
  #     user = "some-user";
  #     group = "some-group";
  #   };
  # };

  # systemd.service."some-service".serviceConfig.ExecStartPre = [
  #   "${pkgs.myScript}/bin/my-script"
  # ];
  # systemd.service."my-service".after = [ "userborn.service" ];

  /*
    system.activationScripts.setupSecrets.text = ''
      "/var/lib/secrets"
    '';
  */

  users.users."inti" = {
    homeMode = "755";
    uid = 1001;
    isNormalUser = true;
    description = "inti";
    extraGroups = [
      "networkmanager"
      "wheel"
      "libvirtd"
    ];
    shell = pkgs.bash;
    ignoreShellProgramCheck = false;
    packages = with pkgs; [ ];
    openssh.authorizedKeys.keys = [
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC4OqADgjR4tD/2BFBTfhoi8AchffLyayrr0X5FSKC00ONzNpYeynuw9+bVbZ5a+O1EI3PPyCXKlmC4U3ZGl/jJWauhyXvT0068LC+hVwJfBwrHNbaq9b1Urgz2Mcv2tX9jbpi0hnxHwCQDTNtXptgxDvSLdz86gc6cBg48Y0cntSeNbHbvWFrcZ0iXUJYMpSVHNKPyR25r7SeNtXFvXzPTjPq/+wGsfnhXqbNDwec41zMsc4TBxHVKELFa1AaQF4QQ2SPQsWLSJ151EkybM4OfBxLulgqCzBYkHfjlqWuQqCwN9DOgFimoFLWJT9f8PUOHsu8q0ryTx7viyiFXK51enMGvthP4uRLWn6WdDb7zhe48HGbkWkVXETx78u5bL7hyIlMu9L3AB8gWKI7BYD+FrUyZkasK/e+JO0ECoil4c6jasqInvLVcyQY0loVyppL89CGTZZfTreZLv4Tt6rFuF9sBQ/FqDuA2L2wRgPZKRj1HiO3pppiAKuu5EG2Faotoi49WqM+RJD6O1RG7jWjCYKHB8TfiqrObJt9YRjYBctbWlNzZQs6oC1hKsLkfx1fjSA8PLDevPvK5jPgU6cUEFK22GouVxbdp8ZicTsi7AK6xGxJ2uENPAMFIuh6tqU6u9nI7mceK0vv343Y3pvvc0MawH/nS4+kIG57lL8hnNQ== cardno:19_271_673"
    ];
    hashedPasswordFile = config.sops.secrets."users/egor/password".path;
  };
  services.resolved.settings.Resolve = {
    DNS = "9.9.9.9";
  };
  networking.supplicant = {
    "wlp0s20f3" = {
      userControlled = {
        enable = true;
        group = "network";
      };
      extraConf = ''
        ap_scan=1
        p2p_disabled=1
      '';

      configFile = {
        writable = true;
        path = "/etc/wpa_supplicant/imperative.conf";
      };
    };
  };
  environment.persistence."/persist" = {
    /*
      systemd.services = mkSystemdOrdering [
        "sops-install-secrets-for-users"
        "sops-install-secrets"
      ] "/var/lib/secrets";
    */

    directories = [
      #config.services.userborn.passwordFilesLocation
      #"/etc/wpa_supplicant"
      # "/var/lib/secrets"
    ];
    #++ lib.optional (config.system.etc.overlay.mutable && !config.services.userborn.static) [ "/etc" ];
  };
  # fileSystems."/var/lib/secrets".neededForBoot = lib.mkForce true;
}
