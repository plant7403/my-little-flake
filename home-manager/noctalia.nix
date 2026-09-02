{ inputs, lib, ... }:
{
  imports = [
    inputs.noctalia.homeModules.default
  ];

  programs.noctalia = {
    enable = true;
    systemd.enable = true;

    settings = builtins.fromTOML (builtins.readFile ./config/settings.toml);

    customPalettes.stylix = lib.mkForce (builtins.fromJSON (builtins.readFile ./config/stylix.json));
  };
}
