{
  pkgs,
  config,
  ...
}:
let
  ifTheyExist = groups: builtins.filter (group: builtins.hasAttr group config.users.groups) groups;
in
{
  sops.secrets."users/inti/password" = {
    neededForUsers = true;
    sopsFile = ./../../../secrets/common.yaml;

  };
  users.users."inti" = {
    homeMode = "700";
    isNormalUser = true;
    shell = pkgs.xonsh;

    uid = 1000;
    linger = true;
    description = "inti";
    group = "users";

    extraGroups = [
      "networkmanager"
      "wheel"
      "audio"
      "video"
      "input"
      "disk"
      "storage"
      "keys"
    ]
    ++ ifTheyExist [
      "deluge"
      "docker"
      "git"
      "i2c"
      "libvirtd"
      "media"
      "minecraft"
      "network"
      "podman"
      "sync"
      "syncthing"
      "wireshark"
      "42"
      "wpa_supplicant"
    ];
    ignoreShellProgramCheck = false;
    packages = with pkgs; [ ];
    openssh.authorizedKeys.keys = [
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC4OqADgjR4tD/2BFBTfhoi8AchffLyayrr0X5FSKC00ONzNpYeynuw9+bVbZ5a+O1EI3PPyCXKlmC4U3ZGl/jJWauhyXvT0068LC+hVwJfBwrHNbaq9b1Urgz2Mcv2tX9jbpi0hnxHwCQDTNtXptgxDvSLdz86gc6cBg48Y0cntSeNbHbvWFrcZ0iXUJYMpSVHNKPyR25r7SeNtXFvXzPTjPq/+wGsfnhXqbNDwec41zMsc4TBxHVKELFa1AaQF4QQ2SPQsWLSJ151EkybM4OfBxLulgqCzBYkHfjlqWuQqCwN9DOgFimoFLWJT9f8PUOHsu8q0ryTx7viyiFXK51enMGvthP4uRLWn6WdDb7zhe48HGbkWkVXETx78u5bL7hyIlMu9L3AB8gWKI7BYD+FrUyZkasK/e+JO0ECoil4c6jasqInvLVcyQY0loVyppL89CGTZZfTreZLv4Tt6rFuF9sBQ/FqDuA2L2wRgPZKRj1HiO3pppiAKuu5EG2Faotoi49WqM+RJD6O1RG7jWjCYKHB8TfiqrObJt9YRjYBctbWlNzZQs6oC1hKsLkfx1fjSA8PLDevPvK5jPgU6cUEFK22GouVxbdp8ZicTsi7AK6xGxJ2uENPAMFIuh6tqU6u9nI7mceK0vv343Y3pvvc0MawH/nS4+kIG57lL8hnNQ== cardno:19_271_673"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEgYHWat7ALlWLuPWto7dsRhPOKaDF6zYQHqvFGAV+KK herdr-mobile:stellar"
    ];
    hashedPasswordFile = config.sops.secrets."users/inti/password".path;
  };

  # users.groups."42"
  users.groups."42".gid = 4225;

  users.mutableUsers = false;

  services.geoclue2.enable = true;

  programs.zsh.enable = true;
}
