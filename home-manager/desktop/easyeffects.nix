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

  services.easyeffects.extraPresets = {

    # Light preset: autogain + 5-band EQ + limiter (bypassed). Low CPU, good for laptop desktop use.
    light = {
      output = {
        autogain = {
          target = -12;
        };
        blocklist = [ ];
        equalizer = {
          input-gain = 0;
          left = {
            band0 = {
              frequency = 80;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 0.7;
              slope = "x2";
              solo = false;
              type = "Hi-pass";
              width = 4;
            };
            band1 = {
              frequency = 220;
              gain = -2;
              mode = "RLC (MT)";
              mute = false;
              q = 0.7;
              slope = "x1";
              solo = false;
              type = "Bell";
              width = 4;
            };
            band2 = {
              frequency = 1000;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 1.0;
              slope = "x1";
              solo = false;
              type = "Bell";
              width = 4;
            };
            band3 = {
              frequency = 3500;
              gain = 2;
              mode = "BWC (BT)";
              mute = false;
              q = 0.9;
              slope = "x2";
              solo = false;
              type = "Bell";
              width = 4;
            };
            band4 = {
              frequency = 10000;
              gain = 2;
              mode = "LRX (MT)";
              mute = false;
              q = 0.7;
              slope = "x1";
              solo = false;
              type = "Hi-shelf";
              width = 4;
            };
          };
          mode = "IIR";
          num-bands = 5;
          output-gain = 0;
          right = {
            band0 = {
              frequency = 80;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 0.7;
              slope = "x2";
              solo = false;
              type = "Hi-pass";
              width = 4;
            };
            band1 = {
              frequency = 220;
              gain = -2;
              mode = "RLC (MT)";
              mute = false;
              q = 0.7;
              slope = "x1";
              solo = false;
              type = "Bell";
              width = 4;
            };
            band2 = {
              frequency = 1000;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 1.0;
              slope = "x1";
              solo = false;
              type = "Bell";
              width = 4;
            };
            band3 = {
              frequency = 3500;
              gain = 2;
              mode = "BWC (BT)";
              mute = false;
              q = 0.9;
              slope = "x2";
              solo = false;
              type = "Bell";
              width = 4;
            };
            band4 = {
              frequency = 10000;
              gain = 2;
              mode = "LRX (MT)";
              mute = false;
              q = 0.7;
              slope = "x1";
              solo = false;
              type = "Hi-shelf";
              width = 4;
            };
          };
          split-channels = false;
        };
        limiter = {
          alr = false;
          alr-attack = 5;
          alr-knee = 0;
          alr-release = 50;
          attack = 5;
          dithering = "None";
          gain-boost = false;
          input-gain = 0;
          lookahead = 10;
          mode = "Herm Thin";
          output-gain = 0;
          oversampling = "None";
          release = 5;
          sidechain-preamp = 0;
          stereo-link = 100;
          threshold = 0;
        };
        plugins_order = [
          "equalizer"
          "autogain"
          "limiter"
        ];
      };
    };

    # Heavy preset (original): 30-band EQ + exciter + autogain + limiter. Kept for reference.
    # To switch: set services.easyeffects.preset = "my-preset-heavy";
    my-preset-heavy = {
      output = {
        autogain = {
          target = -12;
        };
        blocklist = [

        ];
        equalizer = {
          input-gain = -0.3;
          left = {
            band0 = {
              frequency = 22.59;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band1 = {
              frequency = 28.44;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band2 = {
              frequency = 35.8;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band3 = {
              frequency = 45.07;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band4 = {
              frequency = 56.74;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band5 = {
              frequency = 71.43;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band6 = {
              frequency = 89.93;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band7 = {
              frequency = 113.21;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band8 = {
              frequency = 142.53;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band9 = {
              frequency = 179.43;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band10 = {
              frequency = 225.89;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band11 = {
              frequency = 284.38;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band12 = {
              frequency = 358.02;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band13 = {
              frequency = 450.72;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band14 = {
              frequency = 567.42;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band15 = {
              frequency = 714.34;
              gain = -1;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band16 = {
              frequency = 899.29;
              gain = -2;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band17 = {
              frequency = 1132.15;
              gain = -3.6;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band18 = {
              frequency = 1425.29;
              gain = -2.5;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band19 = {
              frequency = 1794.33;
              gain = -1.5;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band20 = {
              frequency = 2258.93;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band21 = {
              frequency = 2843.82;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band22 = {
              frequency = 3580.16;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band23 = {
              frequency = 4507.15;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band24 = {
              frequency = 5674.16;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band25 = {
              frequency = 7143.35;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band26 = {
              frequency = 8992.94;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band27 = {
              frequency = 11321.45;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band28 = {
              frequency = 14252.86;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band29 = {
              frequency = 17943.28;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
          };
          mode = "IIR";
          num-bands = 30;
          output-gain = -6.5;
          right = {
            band0 = {
              frequency = 22.59;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band1 = {
              frequency = 28.44;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band2 = {
              frequency = 35.8;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band3 = {
              frequency = 45.07;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band4 = {
              frequency = 56.74;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band5 = {
              frequency = 71.43;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band6 = {
              frequency = 89.93;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band7 = {
              frequency = 113.21;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band8 = {
              frequency = 142.53;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band9 = {
              frequency = 179.43;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band10 = {
              frequency = 225.89;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band11 = {
              frequency = 284.38;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band12 = {
              frequency = 358.02;
              gain = 4;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band13 = {
              frequency = 450.72;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band14 = {
              frequency = 567.42;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band15 = {
              frequency = 714.34;
              gain = -1;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band16 = {
              frequency = 899.29;
              gain = -2;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band17 = {
              frequency = 1132.15;
              gain = -3.6;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band18 = {
              frequency = 1425.29;
              gain = -2.5;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band19 = {
              frequency = 1794.33;
              gain = -1.5;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band20 = {
              frequency = 2258.93;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band21 = {
              frequency = 2843.82;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band22 = {
              frequency = 3580.16;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band23 = {
              frequency = 4507.15;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band24 = {
              frequency = 5674.16;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band25 = {
              frequency = 7143.35;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band26 = {
              frequency = 8992.94;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band27 = {
              frequency = 11321.45;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band28 = {
              frequency = 14252.86;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
            band29 = {
              frequency = 17943.28;
              gain = 0;
              mode = "RLC (BT)";
              mute = false;
              q = 4.36;
              slope = "x1";
              solo = false;
              type = "Bell";
            };
          };
          split-channels = false;
        };
        exciter = {
          amount = 6;
          blend = 0;
          ceil = 16000;
          ceil-active = false;
          harmonics = 8.000000000000002;
          input-gain = -2;
          output-gain = 0;
          scope = 5500;
        };
        limiter = {
          alr = false;
          alr-attack = 5;
          alr-knee = 0;
          alr-release = 50;
          attack = 5;
          dithering = "None";
          gain-boost = true;
          input-gain = 0;
          lookahead = 10;
          mode = "Herm Thin";
          output-gain = 0;
          oversampling = "Half x4(3L)";
          release = 5;
          sidechain-preamp = 0;
          stereo-link = 100;
          threshold = 0;
        };
        plugins_order = [
          "equalizer"
          "exciter"
          "autogain"
          "limiter"
        ];
      };
    };

    thinkpad-unsuck = {
      "output" = {
        "bass_enhancer#0" = {
          "amount" = 22.0;
          "blend" = 0.0;
          "bypass" = false;
          "floor" = 10.0;
          "floor-active" = true;
          "harmonics" = 10.0;
          "input-gain" = -6.0;
          "output-gain" = 0.0;
          "scope" = 200.0;
        };
        "blocklist" = [ ];
        "filter#0" = {
          "balance" = 0.0;
          "bypass" = false;
          "equal-mode" = "IIR";
          "frequency" = 140.0;
          "gain" = 0.0;
          "input-gain" = 0.0;
          "mode" = "RLC (BT)";
          "output-gain" = 0.0;
          "quality" = 0.0;
          "slope" = "x3";
          "type" = "High-pass";
          "width" = 4.0;
        };
        "limiter#0" = {
          "alr" = false;
          "alr-attack" = 5.0;
          "alr-knee" = 0.0;
          "alr-release" = 50.0;
          "attack" = 2.0;
          "bypass" = false;
          "dithering" = "None";
          "gain-boost" = false;
          "input-gain" = 0.0;
          "input-to-link" = 0.0;
          "input-to-sidechain" = 0.0;
          "link-to-input" = 0.0;
          "link-to-sidechain" = 0.0;
          "lookahead" = 4.000000000000021;
          "mode" = "Herm Thin";
          "output-gain" = 0.0;
          "oversampling" = "Half x4/24 bit";
          "release" = 8.0;
          "sidechain-preamp" = 0.0;
          "sidechain-to-input" = 0.0;
          "sidechain-to-link" = 0.0;
          "sidechain-type" = "Internal";
          "stereo-link" = 100.0;
          "threshold" = 0.0;
        };
        "multiband_compressor#0" = {
          "band0" = {
            "attack-threshold" = -16.0;
            "attack-time" = 150.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "knee" = -12.0;
            "makeup" = 4.0;
            "mute" = false;
            "ratio" = 5.0;
            "release-threshold" = -80.01;
            "release-time" = 300.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 500.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 10.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "stereo-split-source" = "Left/Right";
          };
          "band1" = {
            "attack-threshold" = -24.0;
            "attack-time" = 150.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "knee" = -9.0;
            "makeup" = 3.0;
            "mute" = false;
            "ratio" = 3.0;
            "release-threshold" = -80.01;
            "release-time" = 200.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 1000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 500.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "split-frequency" = 250.0;
            "stereo-split-source" = "Left/Right";
          };
          "band2" = {
            "attack-threshold" = -24.0;
            "attack-time" = 100.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "knee" = -9.0;
            "makeup" = 3.0;
            "mute" = false;
            "ratio" = 3.0;
            "release-threshold" = -80.01;
            "release-time" = 150.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 2000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 1000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "split-frequency" = 1250.0;
            "stereo-split-source" = "Left/Right";
          };
          "band3" = {
            "attack-threshold" = -24.0;
            "attack-time" = 80.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "knee" = -9.0;
            "makeup" = 4.0;
            "mute" = false;
            "ratio" = 4.0;
            "release-threshold" = -80.01;
            "release-time" = 120.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 4000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 2000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "split-frequency" = 5000.0;
            "stereo-split-source" = "Left/Right";
          };
          "band4" = {
            "attack-threshold" = -12.0;
            "attack-time" = 20.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -80.01;
            "release-time" = 100.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 8000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 4000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "split-frequency" = 4000.0;
            "stereo-split-source" = "Left/Right";
          };
          "band5" = {
            "attack-threshold" = -12.0;
            "attack-time" = 20.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -80.01;
            "release-time" = 100.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 12000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 8000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "split-frequency" = 8000.0;
            "stereo-split-source" = "Left/Right";
          };
          "band6" = {
            "attack-threshold" = -12.0;
            "attack-time" = 20.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -80.01;
            "release-time" = 100.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 16000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 12000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "split-frequency" = 12000.0;
            "stereo-split-source" = "Left/Right";
          };
          "band7" = {
            "attack-threshold" = -12.0;
            "attack-time" = 20.0;
            "boost-amount" = 6.0;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -80.01;
            "release-time" = 100.0;
            "sidechain-custom-highcut-filter" = false;
            "sidechain-custom-lowcut-filter" = false;
            "sidechain-highcut-frequency" = 20000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 16000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "sidechain-type" = "Internal";
            "solo" = false;
            "split-frequency" = 16000.0;
            "stereo-split-source" = "Left/Right";
          };
          "bypass" = false;
          "compressor-mode" = "Modern";
          "dry" = -80.01;
          "envelope-boost" = "None";
          "input-gain" = 0.0;
          "input-to-link" = 0.0;
          "input-to-sidechain" = 0.0;
          "link-to-input" = 0.0;
          "link-to-sidechain" = 0.0;
          "output-gain" = 0.0;
          "sidechain-to-input" = 0.0;
          "sidechain-to-link" = 0.0;
          "stereo-split" = false;
          "wet" = 0.0;
        };
        "plugins_order" = [
          "filter#0"
          "bass_enhancer#0"
          "multiband_compressor#0"
          "stereo_tools#0"
          "limiter#0"
        ];
        "stereo_tools#0" = {
          "balance-in" = 0.0;
          "balance-out" = 0.0;
          "bypass" = false;
          "delay" = 0.0;
          "dry" = -100.0;
          "input-gain" = 0.0;
          "middle-level" = 0.0;
          "middle-panorama" = 0.0;
          "mode" = "LR > LR (Stereo Default)";
          "mutel" = false;
          "muter" = false;
          "output-gain" = 0.0;
          "phasel" = false;
          "phaser" = false;
          "sc-level" = 1.0;
          "side-balance" = 0.0;
          "side-level" = 0.0;
          "softclip" = false;
          "stereo-base" = 0.30000000000000004;
          "stereo-phase" = 0.0;
          "wet" = 0.0;
        };
      };
    };

    GentleDynamics = {
      "output" = {
        "blocklist" = [ ];
        "filter#0" = {
          "balance" = 0.0;
          "bypass" = false;
          "equal-mode" = "FIR";
          "frequency" = 18.0;
          "gain" = 0.0;
          "input-gain" = 0.0;
          "mode" = "BWC (BT)";
          "output-gain" = 0.0;
          "quality" = 0.8999999761581421;
          "slope" = "x6";
          "type" = "High-pass";
          "width" = 4.0;
        };
        "level_meter#0" = {
          "bypass" = false;
        };
        "limiter#0" = {
          "alr" = false;
          "alr-attack" = 3.0;
          "alr-knee" = 0.0;
          "alr-release" = 50.0;
          "attack" = 0.25;
          "bypass" = false;
          "dithering" = "24bit";
          "external-sidechain" = false;
          "gain-boost" = false;
          "input-gain" = 0.0;
          "lookahead" = 8.0;
          "mode" = "Herm Thin";
          "output-gain" = -0.6;
          "oversampling" = "Full x8(3L)";
          "release" = 16.0;
          "sidechain-preamp" = 0.0;
          "stereo-link" = 100.0;
          "threshold" = -2.000000238418579;
        };
        "multiband_compressor#0" = {
          "band0" = {
            "attack-threshold" = -40.0;
            "attack-time" = 100.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Upward";
            "compressor-enable" = true;
            "external-sidechain" = false;
            "knee" = 0.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.149999976158142;
            "release-threshold" = -100.0;
            "release-time" = 300.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 100.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 18.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "stereo-split-source" = "Left/Right";
          };
          "band1" = {
            "attack-threshold" = -20.0;
            "attack-time" = 60.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -12.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.850000023841858;
            "release-threshold" = -100.0;
            "release-time" = 200.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 200.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 100.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 100.0;
            "stereo-split-source" = "Left/Right";
          };
          "band2" = {
            "attack-threshold" = -18.0;
            "attack-time" = 40.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -8.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.649999976158142;
            "release-threshold" = -100.0;
            "release-time" = 160.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 400.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 200.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 200.0;
            "stereo-split-source" = "Left/Right";
          };
          "band3" = {
            "attack-threshold" = -16.0;
            "attack-time" = 30.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.5499999523162842;
            "release-threshold" = -100.0;
            "release-time" = 140.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 800.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 400.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 400.0;
            "stereo-split-source" = "Left/Right";
          };
          "band4" = {
            "attack-threshold" = -15.0;
            "attack-time" = 25.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.999999761581421;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.4500000476837158;
            "release-threshold" = -100.0;
            "release-time" = 120.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 1600.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 800.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 800.0;
            "stereo-split-source" = "Left/Right";
          };
          "band5" = {
            "attack-threshold" = -14.0;
            "attack-time" = 20.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.350000023841858;
            "release-threshold" = -100.0;
            "release-time" = 100.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 3200.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 1600.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 1600.0;
            "stereo-split-source" = "Left/Right";
          };
          "band6" = {
            "attack-threshold" = -28.0;
            "attack-time" = 10.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Upward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.999999761581421;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.059999942779541;
            "release-threshold" = -100.0;
            "release-time" = 80.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 8000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 3200.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 3200.0;
            "stereo-split-source" = "Left/Right";
          };
          "band7" = {
            "attack-threshold" = -34.0;
            "attack-time" = 5.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Upward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = 0.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0399999618530273;
            "release-threshold" = -100.0;
            "release-time" = 60.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 20000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 8000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 8000.0;
            "stereo-split-source" = "Left/Right";
          };
          "bypass" = false;
          "compressor-mode" = "Modern";
          "dry" = -100.0;
          "envelope-boost" = "None";
          "input-gain" = 0.0;
          "output-gain" = 0.0;
          "stereo-split" = false;
          "wet" = 0.0;
        };
        "plugins_order" = [
          "filter#0"
          "multiband_compressor#0"
          "limiter#0"
          "level_meter#0"
        ];
      };
    };
    GentleDynamics-Feather-Loudness = {
      "output" = {
        "blocklist" = [ ];
        "compressor#0" = {
          "attack" = 30.0;
          "boost-amount" = 1.499999761581421;
          "boost-threshold" = -60.0;
          "bypass" = false;
          "dry" = 0.0;
          "hpf-frequency" = 200.0;
          "hpf-mode" = "24 dB/oct";
          "input-gain" = 0.0;
          "knee" = -6.0;
          "lpf-frequency" = 6000.0;
          "lpf-mode" = "24 dB/oct";
          "makeup" = 2.0;
          "mode" = "Downward";
          "output-gain" = -1.0;
          "ratio" = 1.5;
          "release" = 180.0;
          "release-threshold" = -25.0;
          "sidechain" = {
            "lookahead" = 0.0;
            "mode" = "RMS";
            "preamp" = 0.0;
            "reactivity" = 30.0;
            "source" = "Middle";
            "stereo-split-source" = "Left/Right";
            "type" = "Feed-forward";
          };
          "stereo-split" = false;
          "threshold" = -14.0;
          "wet" = -25.0;
        };
        "filter#0" = {
          "balance" = 0.0;
          "bypass" = false;
          "equal-mode" = "IIR";
          "frequency" = 18.0;
          "gain" = 0.0;
          "input-gain" = 0.0;
          "mode" = "APO (DR)";
          "output-gain" = 0.0;
          "quality" = 0.8999999761581421;
          "slope" = "x4";
          "type" = "High-pass";
          "width" = 4.0;
        };
        "level_meter#0" = {
          "bypass" = false;
        };
        "limiter#0" = {
          "alr" = false;
          "alr-attack" = 3.0;
          "alr-knee" = 0.0;
          "alr-release" = 50.0;
          "attack" = 1.0;
          "bypass" = false;
          "dithering" = "24bit";
          "external-sidechain" = false;
          "gain-boost" = false;
          "input-gain" = 0.0;
          "lookahead" = 8.0;
          "mode" = "Herm Thin";
          "output-gain" = 0.0;
          "oversampling" = "Full x8(3L)";
          "release" = 20.0;
          "sidechain-preamp" = 0.0;
          "stereo-link" = 100.0;
          "threshold" = -2.8;
        };
        "multiband_compressor#0" = {
          "band0" = {
            "attack-threshold" = -40.0;
            "attack-time" = 100.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Upward";
            "compressor-enable" = true;
            "external-sidechain" = false;
            "knee" = 0.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.149999976158142;
            "release-threshold" = -100.0;
            "release-time" = 300.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 100.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 18.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "stereo-split-source" = "Left/Right";
          };
          "band1" = {
            "attack-threshold" = -20.0;
            "attack-time" = 60.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -12.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.850000023841858;
            "release-threshold" = -100.0;
            "release-time" = 200.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 200.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 100.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 100.0;
            "stereo-split-source" = "Left/Right";
          };
          "band2" = {
            "attack-threshold" = -18.0;
            "attack-time" = 40.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -8.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.649999976158142;
            "release-threshold" = -100.0;
            "release-time" = 160.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 400.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 200.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 200.0;
            "stereo-split-source" = "Left/Right";
          };
          "band3" = {
            "attack-threshold" = -16.0;
            "attack-time" = 30.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.5499999523162842;
            "release-threshold" = -100.0;
            "release-time" = 140.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 800.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 400.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 400.0;
            "stereo-split-source" = "Left/Right";
          };
          "band4" = {
            "attack-threshold" = -15.0;
            "attack-time" = 25.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.999999761581421;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.4500000476837158;
            "release-threshold" = -100.0;
            "release-time" = 120.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 1600.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 800.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 800.0;
            "stereo-split-source" = "Left/Right";
          };
          "band5" = {
            "attack-threshold" = -14.0;
            "attack-time" = 20.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.350000023841858;
            "release-threshold" = -100.0;
            "release-time" = 100.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 3200.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 1600.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 1600.0;
            "stereo-split-source" = "Left/Right";
          };
          "band6" = {
            "attack-threshold" = -30.0;
            "attack-time" = 10.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Upward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0399999618530273;
            "release-threshold" = -100.0;
            "release-time" = 80.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 8000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 3200.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 3200.0;
            "stereo-split-source" = "Left/Right";
          };
          "band7" = {
            "attack-threshold" = -32.0;
            "attack-time" = 5.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Upward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0299999713897705;
            "release-threshold" = -100.0;
            "release-time" = 60.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 20000.0;
            "sidechain-lookahead" = 0.0;
            "sidechain-lowcut-frequency" = 8000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 8000.0;
            "stereo-split-source" = "Left/Right";
          };
          "bypass" = false;
          "compressor-mode" = "Modern";
          "dry" = -100.0;
          "envelope-boost" = "None";
          "input-gain" = 0.0;
          "output-gain" = -0.3;
          "stereo-split" = false;
          "wet" = 0.0;
        };
        "plugins_order" = [
          "filter#0"
          "multiband_compressor#0"
          "compressor#0"
          "stereo_tools#0"
          "limiter#0"
          "level_meter#0"
        ];
        "stereo_tools#0" = {
          "balance-in" = 0.0;
          "balance-out" = 0.0;
          "bypass" = false;
          "delay" = 0.0;
          "input-gain" = 0.0;
          "middle-level" = 1.0;
          "middle-panorama" = 0.0;
          "mode" = "LR > LR (Stereo Default)";
          "mutel" = false;
          "muter" = false;
          "output-gain" = -1.0;
          "phasel" = false;
          "phaser" = false;
          "sc-level" = 1.0;
          "side-balance" = 0.0;
          "side-level" = 0.9;
          "softclip" = false;
          "stereo-base" = 0.0;
          "stereo-phase" = 0.0;
        };
      };
    };
    GentleDynamics-Dialogue-Clarity-Engine = {
      "output" = {
        "blocklist" = [ ];
        "compressor#1" = {
          "attack" = 35.0;
          "boost-amount" = 1.0;
          "boost-threshold" = -60.0;
          "bypass" = false;
          "dry" = -100.0;
          "hpf-frequency" = 150.0;
          "hpf-mode" = "12 dB/oct";
          "input-gain" = 0.0;
          "knee" = -8.0;
          "lpf-frequency" = 6000.0;
          "lpf-mode" = "12 dB/oct";
          "makeup" = 0.0;
          "mode" = "Downward";
          "output-gain" = 0.0;
          "ratio" = 1.7;
          "release" = 300.0;
          "release-threshold" = -100.0;
          "sidechain" = {
            "lookahead" = 3.0;
            "mode" = "RMS";
            "preamp" = 0.0;
            "reactivity" = 80.0;
            "source" = "Middle";
            "stereo-split-source" = "Left/Right";
            "type" = "Feed-forward";
          };
          "stereo-split" = false;
          "threshold" = -22.0;
          "wet" = 0.0;
        };
        "compressor#2" = {
          "attack" = 100.0;
          "boost-amount" = 5.999999046325684;
          "boost-threshold" = -60.0;
          "bypass" = false;
          "dry" = 0.0;
          "hpf-frequency" = 100.0;
          "hpf-mode" = "12 dB/oct";
          "input-gain" = 0.0;
          "knee" = -12.0;
          "lpf-frequency" = 10000.0;
          "lpf-mode" = "12 dB/oct";
          "makeup" = 0.0;
          "mode" = "Downward";
          "output-gain" = -2.0;
          "ratio" = 2.35;
          "release" = 400.0;
          "release-threshold" = -100.0;
          "sidechain" = {
            "lookahead" = 3.0;
            "mode" = "RMS";
            "preamp" = 0.0;
            "reactivity" = 80.0;
            "source" = "Middle";
            "stereo-split-source" = "Left/Right";
            "type" = "Feed-forward";
          };
          "stereo-split" = false;
          "threshold" = -27.0;
          "wet" = -6.0;
        };
        "deesser#0" = {
          "bypass" = false;
          "detection" = "RMS";
          "f1-freq" = 8000.0;
          "f1-level" = 0.0;
          "f2-freq" = 6800.0;
          "f2-level" = 4.5;
          "f2-q" = 4.0;
          "input-gain" = 0.0;
          "laxity" = 10;
          "makeup" = 0.0;
          "mode" = "Wide";
          "output-gain" = 0.0;
          "ratio" = 1.0;
          "sc-listen" = false;
          "threshold" = -26.0;
        };
        "expander#0" = {
          "attack" = 45.0;
          "bypass" = false;
          "dry" = -100.0;
          "hpf-frequency" = 120.0;
          "hpf-mode" = "12 dB/oct";
          "input-gain" = 0.0;
          "knee" = -6.0;
          "lpf-frequency" = 20000.0;
          "lpf-mode" = "12 dB/oct";
          "makeup" = 0.0;
          "mode" = "Downward";
          "output-gain" = 0.0;
          "ratio" = 1.7999999523162842;
          "release" = 250.0;
          "release-threshold" = -100.0;
          "sidechain" = {
            "lookahead" = 3.0;
            "mode" = "Peak";
            "preamp" = 0.0;
            "reactivity" = 120.0;
            "source" = "Middle";
            "stereo-split-source" = "Left/Right";
            "type" = "Internal";
          };
          "stereo-split" = false;
          "threshold" = -50.0;
          "wet" = 0.0;
        };
        "filter#0" = {
          "balance" = 0.0;
          "bypass" = false;
          "equal-mode" = "IIR";
          "frequency" = 18.0;
          "gain" = 0.0;
          "input-gain" = 0.0;
          "mode" = "APO (DR)";
          "output-gain" = 0.0;
          "quality" = 0.7;
          "slope" = "x4";
          "type" = "High-pass";
          "width" = 4.0;
        };
        "level_meter#0" = {
          "bypass" = false;
        };
        "limiter#0" = {
          "alr" = false;
          "alr-attack" = 3.0;
          "alr-knee" = 0.0;
          "alr-release" = 50.0;
          "attack" = 3.0;
          "bypass" = false;
          "dithering" = "24bit";
          "external-sidechain" = false;
          "gain-boost" = false;
          "input-gain" = 0.0;
          "lookahead" = 5.0;
          "mode" = "Herm Thin";
          "output-gain" = 0.0;
          "oversampling" = "Full x8(3L)";
          "release" = 20.0;
          "sidechain-preamp" = 0.0;
          "stereo-link" = 100.0;
          "threshold" = -1.5;
        };
        "multiband_compressor#0" = {
          "band0" = {
            "attack-threshold" = -30.0;
            "attack-time" = 150.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "external-sidechain" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -100.0;
            "release-time" = 400.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 120.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 20.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "stereo-split-source" = "Left/Right";
          };
          "band1" = {
            "attack-threshold" = -30.0;
            "attack-time" = 100.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -8.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.100000023841858;
            "release-threshold" = -35.0;
            "release-time" = 300.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 250.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 120.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 10.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 120.0;
            "stereo-split-source" = "Left/Right";
          };
          "band2" = {
            "attack-threshold" = -30.0;
            "attack-time" = 30.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Upward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -8.0;
            "makeup" = 1.5;
            "mute" = false;
            "ratio" = 2.5;
            "release-threshold" = -35.0;
            "release-time" = 400.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 3500.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 300.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 80.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 250.0;
            "stereo-split-source" = "Left/Right";
          };
          "band3" = {
            "attack-threshold" = -30.0;
            "attack-time" = 10.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.999999761581421;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.100000023841858;
            "release-threshold" = -100.0;
            "release-time" = 80.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 8000.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 3500.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 80.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 3500.0;
            "stereo-split-source" = "Left/Right";
          };
          "band4" = {
            "attack-threshold" = -34.0;
            "attack-time" = 8.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = true;
            "external-sidechain" = false;
            "knee" = -3.999999761581421;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.100000023841858;
            "release-threshold" = -100.0;
            "release-time" = 60.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 20000.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 8000.0;
            "sidechain-mode" = "Peak";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 80.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 8000.0;
            "stereo-split-source" = "Left/Right";
          };
          "band5" = {
            "attack-threshold" = -30.0;
            "attack-time" = 50.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = false;
            "external-sidechain" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -100.0;
            "release-time" = 200.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 8000.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 6000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 80.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 20000.0;
            "stereo-split-source" = "Left/Right";
          };
          "band6" = {
            "attack-threshold" = -30.0;
            "attack-time" = 50.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = false;
            "external-sidechain" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -100.0;
            "release-time" = 200.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 10500.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 8000.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 80.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 8000.0;
            "stereo-split-source" = "Left/Right";
          };
          "band7" = {
            "attack-threshold" = -50.0;
            "attack-time" = 50.0;
            "boost-amount" = 5.999999046325684;
            "boost-threshold" = -72.0;
            "compression-mode" = "Downward";
            "compressor-enable" = true;
            "enable-band" = false;
            "external-sidechain" = false;
            "knee" = -6.0;
            "makeup" = 0.0;
            "mute" = false;
            "ratio" = 1.0;
            "release-threshold" = -100.0;
            "release-time" = 200.0;
            "sidechain-custom-highcut-filter" = true;
            "sidechain-custom-lowcut-filter" = true;
            "sidechain-highcut-frequency" = 20000.0;
            "sidechain-lookahead" = 3.0;
            "sidechain-lowcut-frequency" = 10500.0;
            "sidechain-mode" = "RMS";
            "sidechain-preamp" = 0.0;
            "sidechain-reactivity" = 80.0;
            "sidechain-source" = "Middle";
            "solo" = false;
            "split-frequency" = 10500.0;
            "stereo-split-source" = "Left/Right";
          };
          "bypass" = false;
          "compressor-mode" = "Modern";
          "dry" = 0.0;
          "envelope-boost" = "None";
          "input-gain" = 0.0;
          "output-gain" = 0.0;
          "stereo-split" = false;
          "wet" = -6.0;
        };
        "plugins_order" = [
          "expander#0"
          "filter#0"
          "multiband_compressor#0"
          "compressor#1"
          "compressor#2"
          "deesser#0"
          "stereo_tools#0"
          "limiter#0"
          "level_meter#0"
        ];
        "stereo_tools#0" = {
          "balance-in" = 0.0;
          "balance-out" = 0.0;
          "bypass" = false;
          "delay" = 0.0;
          "input-gain" = 0.0;
          "middle-level" = 1.0;
          "middle-panorama" = 0.0;
          "mode" = "LR > LR (Stereo Default)";
          "mutel" = false;
          "muter" = false;
          "output-gain" = -1.0;
          "phasel" = false;
          "phaser" = false;
          "sc-level" = 1.0;
          "side-balance" = 0.0;
          "side-level" = 0.9;
          "softclip" = false;
          "stereo-base" = 0.0;
          "stereo-phase" = 0.0;
        };
      };
    };
    Masc-NPR-Voice-and-Noise = {
      "input" = {
        "blocklist" = [ ];
        "compressor#0" = {
          "attack" = 15.0;
          "boost-amount" = 0.0;
          "boost-threshold" = -72.0;
          "bypass" = false;
          "dry" = -80.01;
          "hpf-frequency" = 10.0;
          "hpf-mode" = "Off";
          "input-gain" = 0.0;
          "input-to-link" = 0.0;
          "input-to-sidechain" = 0.0;
          "knee" = -6.0;
          "link-to-input" = 0.0;
          "link-to-sidechain" = 0.0;
          "lpf-frequency" = 20000.0;
          "lpf-mode" = "Off";
          "makeup" = 3.0;
          "mode" = "Downward";
          "output-gain" = 0.0;
          "ratio" = 3.0;
          "release" = 200.0;
          "release-threshold" = -40.0;
          "sidechain" = {
            "lookahead" = 0.0;
            "mode" = "RMS";
            "preamp" = 0.0;
            "reactivity" = 10.0;
            "source" = "Middle";
            "stereo-split-source" = "Left/Right";
            "type" = "Feed-forward";
          };
          "sidechain-to-input" = 0.0;
          "sidechain-to-link" = 0.0;
          "stereo-split" = false;
          "threshold" = -18.0;
          "wet" = 0.0;
        };
        "deepfilternet#0" = {
          "attenuation-limit" = 100.0;
          "bypass" = false;
          "input-gain" = 0.0;
          "max-df-processing-threshold" = 20.0;
          "max-erb-processing-threshold" = 30.0;
          "min-processing-buffer" = 0;
          "min-processing-threshold" = 5.0;
          "output-gain" = 0.0;
          "post-filter-beta" = 0.019999999552965164;
        };
        "deesser#0" = {
          "bypass" = false;
          "detection" = "RMS";
          "f1-freq" = 4000.0;
          "f1-level" = -6.0;
          "f2-freq" = 8000.0;
          "f2-level" = -6.0;
          "f2-q" = 1.5;
          "input-gain" = 0.0;
          "laxity" = 15;
          "makeup" = 0.0;
          "mode" = "Split";
          "output-gain" = 0.0;
          "ratio" = 3.0;
          "sc-listen" = false;
          "threshold" = -22.0;
        };
        "equalizer#0" = {
          "balance" = 0.1;
          "bypass" = false;
          "input-gain" = 0.0;
          "left" = {
            "band0" = {
              "frequency" = 80.0;
              "gain" = 0.0;
              "mode" = "RLC (BT)";
              "mute" = false;
              "q" = 0.7;
              "slope" = "x2";
              "solo" = false;
              "type" = "Hi-pass";
              "width" = 4.0;
            };
            "band1" = {
              "frequency" = 220.0;
              "gain" = -2.0;
              "mode" = "RLC (MT)";
              "mute" = false;
              "q" = 0.7;
              "slope" = "x1";
              "solo" = false;
              "type" = "Bell";
              "width" = 4.0;
            };
            "band2" = {
              "frequency" = 350.0;
              "gain" = -2.0;
              "mode" = "BWC (MT)";
              "mute" = false;
              "q" = 1.2;
              "slope" = "x2";
              "solo" = false;
              "type" = "Bell";
              "width" = 4.0;
            };
            "band3" = {
              "frequency" = 3500.0;
              "gain" = 2.0;
              "mode" = "BWC (BT)";
              "mute" = false;
              "q" = 0.9;
              "slope" = "x2";
              "solo" = false;
              "type" = "Bell";
              "width" = 4.0;
            };
            "band4" = {
              "frequency" = 10000.0;
              "gain" = 2.0;
              "mode" = "LRX (MT)";
              "mute" = false;
              "q" = 0.7;
              "slope" = "x1";
              "solo" = false;
              "type" = "Hi-shelf";
              "width" = 4.0;
            };
          };
          "mode" = "IIR";
          "num-bands" = 5;
          "output-gain" = 0.0;
          "pitch-left" = 0.0;
          "pitch-right" = 0.0;
          "right" = {
            "band0" = {
              "frequency" = 80.0;
              "gain" = 0.0;
              "mode" = "RLC (BT)";
              "mute" = false;
              "q" = 0.7;
              "slope" = "x2";
              "solo" = false;
              "type" = "Hi-pass";
              "width" = 4.0;
            };
            "band1" = {
              "frequency" = 220.0;
              "gain" = -2.0;
              "mode" = "RLC (MT)";
              "mute" = false;
              "q" = 0.7;
              "slope" = "x1";
              "solo" = false;
              "type" = "Bell";
              "width" = 4.0;
            };
            "band2" = {
              "frequency" = 350.0;
              "gain" = -2.0;
              "mode" = "BWC (MT)";
              "mute" = false;
              "q" = 1.2;
              "slope" = "x2";
              "solo" = false;
              "type" = "Bell";
              "width" = 4.0;
            };
            "band3" = {
              "frequency" = 3500.0;
              "gain" = 2.0;
              "mode" = "BWC (BT)";
              "mute" = false;
              "q" = 0.9;
              "slope" = "x2";
              "solo" = false;
              "type" = "Bell";
              "width" = 4.0;
            };
            "band4" = {
              "frequency" = 10000.0;
              "gain" = 2.0;
              "mode" = "LRX (MT)";
              "mute" = false;
              "q" = 0.7;
              "slope" = "x1";
              "solo" = false;
              "type" = "Hi-shelf";
              "width" = 4.0;
            };
          };
          "split-channels" = false;
        };
        "gate#0" = {
          "attack" = 5.0;
          "bypass" = false;
          "curve-threshold" = -50.0;
          "curve-zone" = -2.0;
          "dry" = -80.01;
          "hpf-frequency" = 10.0;
          "hpf-mode" = "Off";
          "hysteresis" = true;
          "hysteresis-threshold" = -3.0;
          "hysteresis-zone" = -1.0;
          "input-gain" = 0.0;
          "input-to-link" = 0.0;
          "input-to-sidechain" = 0.0;
          "link-to-input" = 0.0;
          "link-to-sidechain" = 0.0;
          "lpf-frequency" = 20000.0;
          "lpf-mode" = "Off";
          "makeup" = 1.0;
          "output-gain" = 0.0;
          "reduction" = -12.0;
          "release" = 250.0;
          "sidechain" = {
            "lookahead" = 0.0;
            "mode" = "RMS";
            "preamp" = 0.0;
            "reactivity" = 10.0;
            "source" = "Middle";
            "stereo-split-source" = "Left/Right";
            "type" = "Internal";
          };
          "sidechain-to-input" = 0.0;
          "sidechain-to-link" = 0.0;
          "stereo-split" = false;
          "wet" = -1.0;
        };
        "limiter#0" = {
          "alr" = false;
          "alr-attack" = 5.0;
          "alr-knee" = 0.0;
          "alr-release" = 50.0;
          "attack" = 2.0;
          "bypass" = false;
          "dithering" = "16bit";
          "gain-boost" = false;
          "input-gain" = 0.0;
          "input-to-link" = 0.0;
          "input-to-sidechain" = 0.0;
          "link-to-input" = 0.0;
          "link-to-sidechain" = 0.0;
          "lookahead" = 2.0;
          "mode" = "Herm Wide";
          "output-gain" = 0.0;
          "oversampling" = "None";
          "release" = 5.0;
          "sidechain-preamp" = 0.0;
          "sidechain-to-input" = 0.0;
          "sidechain-to-link" = 0.0;
          "sidechain-type" = "Internal";
          "stereo-link" = 100.0;
          "threshold" = -1.5;
        };
        "plugins_order" = [
          "rnnoise#0"
          "deepfilternet#0"
          "gate#0"
          "equalizer#0"
          "compressor#0"
          "deesser#0"
          "limiter#0"
        ];
        "rnnoise#0" = {
          "bypass" = false;
          "enable-vad" = false;
          "input-gain" = 0.0;
          "model-name" = "\"\"";
          "output-gain" = 0.0;
          "release" = 20.0;
          "use-standard-model" = true;
          "vad-thres" = 30.0;
          "wet" = 0.0;
        };
      };
    };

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
