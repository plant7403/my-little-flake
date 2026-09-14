{ pkgs, lib, ... }:
{
  home.packages = with pkgs; [
    easyeffects
  ];
  services.easyeffects.enable = true;
  # programs.easyeffects.preset = "light" — lightweight autogain + 5-band EQ; heavy preset preserved as my-preset-heavy below
  services.easyeffects.preset = "light";

  systemd.user.services.easyeffects = {
    Unit = {
      Description = lib.mkForce "EasyEffects";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = lib.mkForce "${pkgs.easyeffects}/bin/easyeffects --gapplication-service";
      Restart = "on-failure";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Preset blobs externalized to ./easyeffects/presets/*.json (reorg todo 7).
  # Each file is the evaluated preset value (nix eval --json), loaded back with
  # fromJSON — pure move, drv-pair proven identical. Light preset: autogain +
  # 5-band EQ + limiter (bypassed). Low CPU, good for laptop desktop use.
  services.easyeffects.extraPresets = {
    light = builtins.fromJSON (builtins.readFile ./easyeffects/presets/light.json);
    my-preset-heavy = builtins.fromJSON (builtins.readFile ./easyeffects/presets/my-preset-heavy.json);
    thinkpad-unsuck = builtins.fromJSON (builtins.readFile ./easyeffects/presets/thinkpad-unsuck.json);
    GentleDynamics = builtins.fromJSON (builtins.readFile ./easyeffects/presets/GentleDynamics.json);
    GentleDynamics-Feather-Loudness = builtins.fromJSON (
      builtins.readFile ./easyeffects/presets/GentleDynamics-Feather-Loudness.json
    );
    GentleDynamics-Dialogue-Clarity-Engine = builtins.fromJSON (
      builtins.readFile ./easyeffects/presets/GentleDynamics-Dialogue-Clarity-Engine.json
    );
    Masc-NPR-Voice-and-Noise = builtins.fromJSON (
      builtins.readFile ./easyeffects/presets/Masc-NPR-Voice-and-Noise.json
    );
  };

  home.persistence."/persist" = {
    directories = [
      ".config/easyeffects"
      ".local/share/easyeffects"
    ];
    files = [
    ];
  };
}
