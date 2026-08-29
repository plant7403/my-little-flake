{
  lib,
  config,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.modules.sound;
in
{
  options.modules.sound = {
    enable = mkEnableOption "service";
  };

  config = mkIf cfg.enable {
    # Remove sound.enable or set it to false if you had it set previously, as sound.enable is only meant for ALSA-based configurations

    # rtkit is optional but recommended
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      # If you want to use JACK applications, uncomment this
      jack.enable = true;
    };
    services.pipewire.extraConfig.pipewire."92-low-latency" = {
      "context.properties" = {
        "default.clock.rate" = 48000;
        "default.clock.quantum" = 32;
        "default.clock.min-quantum" = 32;
        "default.clock.max-quantum" = 32;
      };
    };
    services.pipewire.extraConfig.pipewire-pulse."92-low-latency" = {
      "context.properties" = [
        {
          name = "libpipewire-module-protocol-pulse";
          args = { };
        }
      ];
      "pulse.properties" = {
        "pulse.min.req" = "32/48000";
        "pulse.default.req" = "32/48000";
        "pulse.max.req" = "32/48000";
        "pulse.min.quantum" = "32/48000";
        "pulse.max.quantum" = "32/48000";
      };
      "stream.properties" = {
        "node.latency" = "32/48000";
        "resample.quality" = 1;
      };
    };
    services.pipewire.wireplumber.configPackages = [
      (pkgs.writeTextDir "share/wireplumber/main.lua.d/99-alsa-lowlatency.lua" ''
        alsa_monitor.rules = {
          {
            matches = {{{ "node.name", "matches", "alsa_output.*" }}};
            apply_properties = {
              ["audio.format"] = "S32LE",
              ["audio.rate"] = "96000", -- for USB soundcards it should be twice your desired rate
              ["api.alsa.period-size"] = 2, -- defaults to 1024, tweak by trial-and-error
              -- ["api.alsa.disable-batch"] = true, -- generally, USB soundcards use the batch mode
            },
          },
        }
      '')
    ];
    services.pipewire.wireplumber = {
      extraConfig = {
        "10-default-volume" = {
          "wireplumber.settings"."device.routes.default-sink-volume" = 0.5; # default is 0.4
        };
      };
    };
    services.pipewire.wireplumber.extraConfig."99-disable-suspend" = {
      "monitor.alsa.rules" = [
        {
          matches = [
            {
              "node.name" = "~alsa_input.*";
            }
            {
              "node.name" = "~alsa_output.*";
            }
          ];
          actions = {
            update-props = {
              "session.suspend-timeout-seconds" = 0;
            };
          };
        }
      ];
    };

    services.pipewire.extraConfig.pipewire = {
      "98-crackling-fix" = {
        "context.properties" = {
          "default.clock.quantum" = 1024;
          "default.clock.min-quantum" = 1024;
          "default.clock.max-quantum" = 8192;
        };
      };
    };

    # additional fix for very bad devices or VM.
    services.pipewire.wireplumber.extraConfig = {
      "99-crackling-fix" = {
        "api.alsa.period-size" = 1024;
        "api.alsa.headroom" = 8192;
      };
    };

    # services.pulseaudio.enable = false;
    #services.pipewire.package = pkgs.pipewire.override {libcameraSupport = false;};
    #/*

  };
}
