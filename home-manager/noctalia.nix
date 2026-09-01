{ inputs, ... }:
{
  imports = [
    inputs.noctalia.homeModules.default
  ];

  programs.noctalia = {
    enable = true;
    systemd.enable = true;

    settings =
      let
        raw = builtins.fromTOML (builtins.readFile ./config/settings.toml);
      in
      removeAttrs raw [ "config_version" ];

    customPalettes.stylix = builtins.fromJSON (builtins.readFile ./config/stylix.json);
  };
}
