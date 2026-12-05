{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  programs.niri = {
    enable = true;
    package = pkgs.niri;
    settings = {
      input = {
        keyboard = {
          xkb = {
            layout = "us,es,ru";
          };
        };
        touchpad = {
          tap = true;
          natural-scroll = true;
          accel-speed = 0.65;
          accel-profile = "adaptive";
        };
        tablet = {
          map-to-output = "eDP-1";
          calibration-matrix = [
            [
              1.0
              0.0
              0.0
            ]
            [
              0.0
              1.0
              0.0
            ]
          ];
        };
        touch = {
          map-to-output = "eDP-1";
        };
        workspace-auto-back-and-forth = true;
        focus-follows-mouse = {
          enable = true;
          max-scroll-amount = "0%";
        };
        mod-key = "Super";
        mod-key-nested = "Alt";
      };

      outputs = {
        "eDP-1" = {
          enable = true;
          scale = 1;
          variable-refresh-rate = false;
          focus-at-startup = true;
          transform = {
            rotation = 0;
          };
          backdrop-color = "#001100";
          position = {
            x = 0;
            y = 840;
          };
        };
        "HDMI-A-1" = {
          variable-refresh-rate = false;
          transform = {
            rotation = 90;
          };
          position = {
            x = 1920;
            y = 0;
          };
        };
        "Some Company CoolMonitor 1234" = {
          variable-refresh-rate = false;
        };
      };

      layout = {
        # Transparent so the empty normal background layer never shows a
        # sliding color over the static backdrop wallpaper (s8qu).
        background-color = "#00000000";
        gaps = 8;
        center-focused-column = "never";
        empty-workspace-above-first = false;
        tab-indicator = {
          gap = 5;
          gaps-between-tabs = 2;
          place-within-column = true;
        };
        preset-column-widths = [
          { proportion = 0.33333; }
          { proportion = 0.5; }
          { proportion = 0.66667; }
          { fixed = 1900; }
        ];
        default-column-width = {
          proportion = 0.5;
        };

        focus-ring = {
          enable = true;
          width = 4;
          active = {
            gradient = {
              from = "#00eaff";
              to = "#ff29a8";
              angle = 180;
              relative-to = "workspace-view";
            };
          };
          inactive = {
            gradient = {
              from = "#505050";
              to = "#808080";
              angle = 180;
              relative-to = "workspace-view";
            };
          };
        };
        border = {
          enable = false;
          active = {
            gradient = {
              from = "#00eaff";
              to = "#ff29a8";
              angle = 45;
              relative-to = "workspace-view";
            };
          };
          inactive = {
            gradient = {
              from = "#404040";
              to = "#909090";
              angle = 45;
              relative-to = "workspace-view";
            };
          };
          urgent = {
            color = "#9b0000";
          };
        };
        shadow = {
          enable = false;
          draw-behind-window = false;
          softness = 30;
          spread = 5;
          offset = {
            x = 0;
            y = 5;
          };
        };
      };

      blur = {
        # qy72: one pass instead of two on Intel iGPU; blur still visible
        # under translucent windows, ~half the per-frame texture work.
        passes = 1;
        offset = 4.0;
        noise = 0.02;
        saturation = 2.0;
      };

      hotkey-overlay = {
        skip-at-startup = true;
      };

      prefer-no-csd = true;

      screenshot-path = "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png";

      spawn-at-startup = [
        {
          command = [
            "dbus-update-activation-environment"
            "WAYLAND_DISPLAY"
            "XDG_CURRENT_DESKTOP=niri"
          ];
        }
        { command = [ "niriusd" ]; }
        {
          command = [
            "wl-paste"
            "--type"
            "text"
            "--watch"
            "cliphist"
            "store"
          ];
        }
        {
          command = [
            "wl-paste"
            "--type"
            "image"
            "--watch"
            "cliphist"
            "store"
          ];
        }
        { command = [ "xwayland-satellite" ]; }
      ];

      # my-little-flake-kouk: Noctalia niri-animations plugin wiring.
      # Base animations live in niri-base-animations.kdl (declarative);
      # the plugin-owned target comes last and wins. Both optional so
      # build-time `niri validate` passes (absolute /home paths only
      # exist at runtime; the generated config.kdl lives in the store,
      # so relative includes would resolve to the store, not ~).
      # niri-flake caa08a2 (2026-11-15 bump) dropped `lib.niri.include`;
      # `includes` now takes paths directly and marks non-store paths
      # optional by default, which is the behaviour `optional` gave us.
      includes = [
        "${config.home.homeDirectory}/.config/niri/base-animations.kdl"
        "${config.home.homeDirectory}/.config/niri/animations.kdl"
      ];

      window-rules = [
        {
          matches = [
            { }
          ];
          # Rounded corners for a modern look.
          geometry-corner-radius = {
            top-right = 20.0;
            top-left = 20.0;
            bottom-right = 20.0;
            bottom-left = 20.0;
          };

          # Clips window contents to the rounded corner boundaries.
          clip-to-geometry = true;
          # opacity 0.2
          draw-border-with-background = false;
        }
        # Noctalia system-stats right-click popup (btop-pane): floating
        # "dropdown" under the bar, left-aligned with the system-stats
        # capsule and big enough that btop doesn't hit its minimum size.
        {
          matches = [
            { app-id = "^btop-pane$"; }
          ];
          open-floating = true;
          default-column-width = {
            fixed = 900;
          };
          default-window-height = {
            fixed = 700;
          };
          default-floating-position = {
            x = 95;
            y = 8;
            relative-to = "top-left";
          };
        }
        {
          matches = [
            { app-id = "^org\.wezfurlong\.wezterm$"; }
          ];
          default-column-width = { };
        }
        {
          matches = [
            {
              app-id = "librewolf$";
              title = "^Picture-in-Picture$";
            }
          ];
          open-floating = true;
        }
        {
          matches = [
            { app-id = "^org\.keepassxc\.KeePassXC$"; }
            { app-id = "^org\.gnome\.World\.Secrets$"; }
          ];
          block-out-from = "screen-capture";
        }
        {
          matches = [
            { app-id = "^signal$"; }
          ];
          block-out-from = "screencast";
        }
        {
          matches = [
            { app-id = "dev.noctalia.Noctalia"; }
          ];
          open-floating = true;
          default-column-width = {
            fixed = 980;
          };
          default-window-height = {
            fixed = 720;
          };
        }
        {
          matches = [
            { app-id = "^thunderbird$"; }
          ];
          open-focused = false;
        }
        {
          matches = [
            { app-id = "warp-taskbar"; }
          ];
          open-focused = false;
        }
      ];

      binds =
        let
          playerctl = lib.getExe pkgs.playerctl;
          wpctl = lib.getExe' pkgs.wireplumber "wpctl";
          brightnessctl = lib.getExe pkgs.brightnessctl;
          alacritty = lib.getExe pkgs.alacritty;
          kitty = lib.getExe pkgs.kitty;
          fuzzel = lib.getExe pkgs.fuzzel;
          # swaylock = lib.getExe pkgs.swaylock;
          # orca = lib.getExe pkgs.orca;
          librewolf = lib.getExe pkgs.librewolf-bin;
          niri = lib.getExe pkgs.niri;
          jq = lib.getExe pkgs.jq;
          noctalia = lib.getExe inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
          power-tier-switch = lib.getExe pkgs.power-tier-switch;
          notify-send = lib.getExe pkgs.libnotify;
          wl-copy = "${pkgs.wl-clipboard}/bin/wl-copy";
          less = "${pkgs.less}/bin/less";
        in
        lib.mergeAttrsList (
          with config.lib.niri.actions;
          [
            # Multimedia
            {
              "XF86AudioPlay".action = spawn "${playerctl}" "play-pause";
              "XF86AudioPause".action = spawn "${playerctl}" "pause";
              "XF86AudioNext".action = spawn "${playerctl}" "next";
              "XF86AudioPrev".action = spawn "${playerctl}" "previous";

              "XF86AudioMute".action = spawn "${wpctl}" "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle";

              "XF86AudioRaiseVolume".action = spawn "${wpctl}" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%";
              "XF86AudioLowerVolume".action = spawn "${wpctl}" "set-volume" "@DEFAULT_AUDIO_SINK@" "5%";

              # Screen
              "XF86MonBrightnessUp".action = spawn "${brightnessctl}" "set" "10%+";
              "XF86MonBrightnessDown".action = spawn "${brightnessctl}" "set" "10%-";

              # Keyboard
              "Shift+XF86MonBrightnessUp".action = spawn "${brightnessctl}" "--device=kbd_backlight" "set" "10%+";
              "Shift+XF86MonBrightnessDown".action = spawn "${
                brightnessctl
              }" "--device=kbd_backlight" "set" "10%-";
            }

            # Bindings
            {
              # my-little-flake-t6pw: deskmat cheatsheet on Mod+? (Mod+Shift+Slash),
              # replacing the default show-hotkey-overlay. Cheatbind stays on Mod+Slash.
              "Mod+Shift+Slash".action = spawn "${lib.getExe pkgs.deskmat}";
              "Mod+Slash".action =
                spawn "${lib.getExe' inputs.cheatbind.packages.x86_64-linux.default "cheatbind"}";

              "Mod+T".action = spawn "${kitty}";
              "Mod+G".action = spawn "${librewolf}";
              "Mod+D".action = spawn "${fuzzel}";
              "Super+Alt+L".action = spawn-sh "noctalia msg session lock";

              "Super+Alt+S".action = spawn-sh "pkill orca || exec orca";

              "XF86AudioMicMute".action = spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";

              "Mod+O".action = toggle-overview;
              "Mod+Q" = {
                # skip-confirmation = true;
                action = close-window;
              };

              "Mod+Left".action = focus-column-left;
              "Mod+Down".action = focus-window-down;
              "Mod+Up".action = focus-window-up;
              "Mod+Right".action = focus-column-right;
              "Mod+H".action = focus-column-left;
              "Mod+J".action = focus-window-down;
              "Mod+K".action = focus-window-up;
              "Mod+L".action = focus-column-right;

              "Mod+Ctrl+Left".action = move-column-left;
              "Mod+Ctrl+Down".action = move-window-down;
              "Mod+Ctrl+Up".action = move-window-up;
              "Mod+Ctrl+Right".action = move-column-right;
              "Mod+Ctrl+H".action = move-column-left;
              "Mod+Ctrl+J".action = move-window-down;
              "Mod+Ctrl+K".action = move-window-up;
              "Mod+Ctrl+L".action = move-column-right;

              "Mod+Home".action = focus-column-first;
              "Mod+End".action = focus-column-last;
              "Mod+Ctrl+Home".action = move-column-to-first;
              "Mod+Ctrl+End".action = move-column-to-last;

              "Mod+Shift+Left".action = focus-monitor-left;
              "Mod+Shift+Down".action = focus-monitor-down;
              "Mod+Shift+Up".action = focus-monitor-up;
              "Mod+Shift+Right".action = focus-monitor-right;
              "Mod+Shift+H".action = focus-monitor-left;
              "Mod+Shift+J".action = focus-monitor-down;
              "Mod+Shift+K".action = focus-monitor-up;
              "Mod+Shift+L".action = focus-monitor-right;

              "Mod+Shift+Ctrl+Left".action = move-column-to-monitor-left;
              "Mod+Shift+Ctrl+Down".action = move-column-to-monitor-down;
              "Mod+Shift+Ctrl+Up".action = move-column-to-monitor-up;
              "Mod+Shift+Ctrl+Right".action = move-column-to-monitor-right;
              "Mod+Shift+Ctrl+H".action = move-column-to-monitor-left;
              "Mod+Shift+Ctrl+J".action = move-column-to-monitor-down;
              "Mod+Shift+Ctrl+K".action = move-column-to-monitor-up;
              "Mod+Shift+Ctrl+L".action = move-column-to-monitor-right;

              "Mod+Page_Down".action = focus-workspace-down;
              "Mod+Page_Up".action = focus-workspace-up;
              "Mod+U".action = focus-workspace-down;
              "Mod+I".action = focus-workspace-up;
              "Mod+Ctrl+Page_Down".action = move-column-to-workspace-down;
              "Mod+Ctrl+Page_Up".action = move-column-to-workspace-up;
              "Mod+Ctrl+U".action = move-column-to-workspace-down;
              "Mod+Ctrl+I".action = move-column-to-workspace-up;

              "Mod+Shift+Page_Down".action = move-workspace-down;
              "Mod+Shift+Page_Up".action = move-workspace-up;
              "Mod+Shift+U".action = move-workspace-down;
              "Mod+Shift+I".action = move-workspace-up;

              "Mod+WheelScrollDown".action = focus-workspace-down;
              "Mod+WheelScrollUp".action = focus-workspace-up;
              "Mod+Ctrl+WheelScrollDown".action = move-column-to-workspace-down;
              "Mod+Ctrl+WheelScrollUp".action = move-column-to-workspace-up;

              "Mod+WheelScrollRight".action = focus-column-right;
              "Mod+WheelScrollLeft".action = focus-column-left;
              "Mod+Ctrl+WheelScrollRight".action = move-column-right;
              "Mod+Ctrl+WheelScrollLeft".action = move-column-left;

              "Mod+Shift+WheelScrollDown".action = focus-column-right;
              "Mod+Shift+WheelScrollUp".action = focus-column-left;
              "Mod+Ctrl+Shift+WheelScrollDown".action = move-column-right;
              "Mod+Ctrl+Shift+WheelScrollUp".action = move-column-left;

              "Mod+1".action = focus-workspace 1;
              "Mod+2".action = focus-workspace 2;
              "Mod+3".action = focus-workspace 3;
              "Mod+4".action = focus-workspace 4;
              "Mod+5".action = focus-workspace 5;
              "Mod+6".action = focus-workspace 6;
              "Mod+7".action = focus-workspace 7;
              "Mod+8".action = focus-workspace 8;
              "Mod+9".action = focus-workspace 9;
              "Mod+Ctrl+1".action.move-column-to-index = 1;
              "Mod+Ctrl+2".action.move-column-to-index = 2;
              "Mod+Ctrl+3".action.move-column-to-index = 3;
              "Mod+Ctrl+4".action.move-column-to-index = 4;
              "Mod+Ctrl+5".action.move-column-to-index = 5;
              "Mod+Ctrl+6".action.move-column-to-index = 6;
              "Mod+Ctrl+7".action.move-column-to-index = 7;
              "Mod+Ctrl+8".action.move-column-to-index = 8;
              "Mod+Ctrl+9".action.move-column-to-index = 9;

              "Mod+BracketLeft".action = consume-or-expel-window-left;
              "Mod+BracketRight".action = consume-or-expel-window-right;

              "Mod+Period".action = expel-window-from-column;

              "Mod+R".action = switch-preset-column-width;
              "Mod+Shift+R".action = switch-preset-column-width-back;

              "Mod+Ctrl+Shift+R".action = switch-preset-window-height;
              "Mod+Ctrl+R".action = reset-window-height;

              "Mod+Shift+Ctrl+1".action = move-workspace-to-index 1;
              "Mod+Shift+Ctrl+2".action = move-workspace-to-index 2;
              "Mod+Shift+Ctrl+3".action = move-workspace-to-index 3;
              "Mod+Shift+Ctrl+4".action = move-workspace-to-index 4;
              "Mod+Shift+Ctrl+5".action = move-workspace-to-index 5;
              "Mod+Shift+Ctrl+6".action = move-workspace-to-index 6;
              "Mod+Shift+Ctrl+7".action = move-workspace-to-index 7;
              "Mod+Shift+Ctrl+8".action = move-workspace-to-index 8;
              "Mod+Shift+Ctrl+9".action = move-workspace-to-index 9;

              "Mod+F".action = maximize-column;
              "Mod+Shift+F".action = fullscreen-window;
              "Mod+M".action = maximize-window-to-edges;
              "Mod+Ctrl+F".action = expand-column-to-available-width;

              "Mod+C".action = center-column;
              "Mod+Ctrl+C".action = center-visible-columns;

              "Mod+Minus".action = {
                set-column-width = "-10%";
              };
              "Mod+Equal".action = {
                set-column-width = "+10%";
              };
              "Mod+Shift+Minus".action = {
                set-window-height = "-10%";
              };
              "Mod+Shift+Equal".action = {
                set-window-height = "+10%";
              };

              "Mod+B".action = toggle-window-floating;
              "Mod+W".action = toggle-column-tabbed-display;

              "Mod+Ctrl+Space".action = switch-layout "next";

              "Mod+TouchpadScrollDown".action = spawn "${wpctl}" "set-volume" "@DEFAULT_AUDIO_SINK@" "0.02+";
              "Mod+TouchpadScrollUp".action = spawn "${wpctl}" "set-volume" "@DEFAULT_AUDIO_SINK@" "0.02-";

              "Print".action = {
                screenshot = { };
              };
              # "Ctrl+Print".action = screenshot-screen;
              # "Alt+Print".action = screenshot-window;

              "Mod+Escape" = {
                allow-inhibiting = false;
                action = toggle-keyboard-shortcuts-inhibit;
              };

              "Mod+Shift+E".action = quit;
              "Ctrl+Alt+Delete".action = quit;

              "Mod+Shift+P".action = power-off-monitors;

              "Mod+Shift+V".action = spawn-sh "noctalia msg panel-toggle clipboard";
              # local plugin: systemctl status for one unit (default sshd).
              "Mod+Shift+S".action = spawn-sh "${noctalia} msg panel-toggle inti/unit-status:panel";
              # local QuickAsk fork: streaming answers from the loopback
              # ip-rotator proxy (http://127.0.0.1:8000).
              "Mod+Alt+A".action = spawn-sh "noctalia msg panel-toggle inti/quickask:panel";
              "Mod+Shift+N".action = spawn-sh "noctalia msg panel-toggle noctalia/notes:panel";
              # my-little-flake-kouk: niri-animations picker (floating panel).
              "Mod+Shift+A".action =
                spawn-sh "noctalia msg panel-toggle imjustdoingmypart/niri-animations:picker";
              # battery-profiles todo 8: manual tier switching via tlp bat|ac only.
              # BINDING CORRECTION (orchestrator verdict, supersedes plan text
              # "Mod+1..4 direct"): Mod+1..7 stay focus-workspace (sacred core
              # UX); tier jumps live on Mod+Shift+1..4; Mod+Shift+B cycles
              # ultra->adv->basic->full; bookmarks panel stays on Mod+Shift+O
              # (no conflict — Mod+Shift+O was free, verified via grep).
              "Mod+Shift+1".action = spawn "${power-tier-switch}" "ultra-tty";
              "Mod+Shift+2".action = spawn "${power-tier-switch}" "adv-tty";
              "Mod+Shift+3".action = spawn "${power-tier-switch}" "basic-gui";
              "Mod+Shift+4".action = spawn "${power-tier-switch}" "full-beautiful";
              "Mod+Shift+B".action = spawn "${power-tier-switch}" "cycle";
              "Mod+Shift+O".action = spawn-sh "noctalia msg panel-toggle dunarand/bookmarks:panel";

              # Noctalia plugin panels that no bar widget exposes. One chord
              # each so every enabled plugin's UI is reachable; Mod+Alt+<key>
              # was free except A/I/O (quickask, window-info, window-json).
              "Mod+Alt+C".action = spawn-sh "${noctalia} msg panel-toggle yuuto/calculator:panel";
              "Mod+Alt+J".action = spawn-sh "${noctalia} msg panel-toggle nightwatch75/file-search:panel";
              "Mod+Alt+E".action = spawn-sh "${noctalia} msg panel-toggle liamwh/emoji-picker:wide";
              "Mod+Alt+R".action = spawn-sh "${noctalia} msg panel-toggle ahmedhossamdev/reading-list:panel";
              "Mod+Alt+G".action = spawn-sh "${noctalia} msg panel-toggle davemhammer/gocryptfs:manager";
              "Mod+Alt+Q".action = spawn-sh "${noctalia} msg panel-toggle dmopp/settings-to-nix:panel";
              "Mod+Alt+L".action = spawn-sh "${noctalia} msg panel-toggle kaler/synced-lyrics:lyrics-panel";
              "Mod+Alt+M".action = spawn-sh "${noctalia} msg panel-toggle tranzem/media-lyrics:panel";
              "Mod+Alt+H".action = spawn-sh "${noctalia} msg panel-toggle icefish/phone-connect:details";
              "Mod+Alt+K".action =
                spawn-sh "${noctalia} msg panel-toggle johnnyp0t/niri-workspace-stack:navigator";
              "Mod+Alt+V".action = spawn-sh "${noctalia} msg panel-toggle davemhammer/obsidian:manager";
              "Mod+Alt+F".action = spawn-sh "${noctalia} msg panel-toggle umedbazarov/webapp-maker:panel";

              # lowcache/dropkitty ships its own helper and expects the
              # compositor (not noctalia) to bind it.
              "Mod+Return".action =
                spawn-sh "$HOME/.local/state/noctalia/plugins/materialized/community/dropkitty/bin/dropkitty toggle";
              "Mod+Shift+Return".action =
                spawn-sh "$HOME/.local/state/noctalia/plugins/materialized/community/dropkitty/bin/dropkitty position";
              "Mod+Alt+Return".action =
                spawn-sh "$HOME/.local/state/noctalia/plugins/materialized/community/dropkitty/bin/dropkitty size";
              "Mod+Ctrl+Return".action =
                spawn-sh "$HOME/.local/state/noctalia/plugins/materialized/community/dropkitty/bin/dropkitty orientation";

              # Window info
              "Mod+Alt+I".action =
                spawn-sh "${niri} msg focused-window | ${notify-send} \"niri window\" \"$(cat)\" & ${niri} msg --json focused-window | ${jq} . | ${alacritty} -e sh -c '${niri} msg focused-window; echo ---; ${niri} msg --json focused-window | ${jq} -C | ${less} -R'";
              "Mod+Alt+O".action =
                spawn-sh "${niri} msg --json focused-window | ${jq} -c . | ${wl-copy} && ${notify-send} \"Window JSON copied\" \"$(${niri} msg --json focused-window | ${jq} -r '.title')\" && ${noctalia} msg panel-toggle weinguyen/opencode-companion:panel";

              "Mod+Y".action = spawn-sh "noctalia msg bar-toggle";

              "Mod+Space".action = spawn-sh "noctalia msg panel-toggle launcher";
              "Mod+S".action = spawn-sh "noctalia msg panel-toggle control-center";
              "Mod+Comma".action = spawn-sh "noctalia msg settings-toggle";
              "Alt+Tab".action = spawn-sh "noctalia msg window-switcher";

              # nirius scratchpad
              "Mod+P".action = spawn-sh "nirius scratchpad-toggle";
              "Mod+E".action = spawn-sh "nirius scratchpad-show";
              # nirius follow-mode (window follows you across workspaces)
              "Mod+Ctrl+P".action = spawn-sh "nirius toggle-follow-mode";

              "XF86AudioRaiseVolume".action = spawn-sh "noctalia msg volume-up";
              "XF86AudioLowerVolume".action = spawn-sh "noctalia msg volume-down";
              "XF86AudioMute".action = spawn-sh "noctalia msg volume-mute";
              "XF86MonBrightnessUp".action = spawn-sh "noctalia msg brightness-up";
              "XF86MonBrightnessDown".action = spawn-sh "noctalia msg brightness-down";

              "Mod+Shift+Ctrl+T".action = toggle-debug-tint;
              "Mod+Shift+Ctrl+O".action = debug-toggle-opaque-regions;
              "Mod+Shift+Ctrl+D".action = debug-toggle-damage;
            }
          ]
        );

      layer-rules = [

        {
          matches = [
            { namespace = "^noctalia-backdrop"; }
            # Static-stack fix (0rfl): noctalia-wallpaper scrolls with
            # workspaces while noctalia-backdrop stays put, doubling the
            # image mid-switch. Pin both in the backdrop so they stack.
            { namespace = "^noctalia-wallpaper$"; }
            # niri-wallpaper-scroll: mpvpaper pans the image itself; pin it
            # so niri does not also scroll it with the workspace.
            { namespace = "^mpvpaper$"; }
          ];
          place-within-backdrop = true;
        }
        {
          matches = [
            { namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd)$"; }
          ];
        }
        {
          matches = [
            { namespace = "noctalia-window-switcher"; }
          ];
        }
      ];

      debug = {
        honor-xdg-activation-with-invalid-serial = true;
      };

      switch-events = {
        # Lid close locks the screen ONLY — never suspend (owner 2026-09-14).
        lid-close = {
          action.spawn = [
            "sh"
            "-c"
            "noctalia msg session lock"
          ];
        };
      };
    };
  };

  # my-little-flake-kouk: Noctalia niri-animations plugin file wiring.
  # Presets are read-only store content from the nirimation flake input
  # (15 shader .kdl files). The plugin target (animations.kdl) stays
  # UNMANAGED — the plugin rewrites it whole on every pick/speed change,
  # so managing it via home.file would make it a read-only symlink and
  # break the plugin's writes.
  xdg.configFile."niri/base-animations.kdl".source = ./niri-base-animations.kdl;
  xdg.configFile."niri/animations".source = inputs.nirimation + "/animations";
}
