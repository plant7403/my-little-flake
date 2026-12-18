# Noctalia settings, mirrored from the GUI by the dmopp/settings-to-nix plugin
# (/home/inti/.local/state/noctalia/settings.toml). Every export overwrites this file.
#
# This file is your backup: keep it somewhere safe, for example in git.
#
# To restore, run this as your user in the directory of this file:
#   $(nix-build --no-out-link ./gui-settings.nix)/bin/noctalia-restore-settings
# It replaces settings.toml (the old one is kept as settings.toml.bak-<time>).
# Then restart Noctalia; it installs the plugins listed here again on startup.
{
  pkgs ? import <nixpkgs> { },
}:
let
  settings = {
    audio = {
      enable_sounds = true;
      sound_volume = 0.4999999888241291;
    };
    backdrop = {
      blur_intensity = 0.1699999962002039;
      tint_intensity = 0.37999999150633812;
    };
    bar = {
      main = {
        background_opacity = 0.82999998144805431;
        border = "primary";
        border_width = 3.0;
        capsule = true;
        capsule_group = [
          {
            accordion = true;
            accordion_direction = "end";
            border = "";
            border_width = 1.0;
            enabled = true;
            fill = "on_primary";
            id = "g2";
            members = [
              "wallpaper"
              "mpvpaper"
              "wallhaven"
              "bar_6"
              "bar_4"
              "toggle"
            ];
            opacity = 0.10000000149011612;
            padding = 4.0;
            radius = 8.0;
          }
          {
            accordion = false;
            accordion_direction = "end";
            border = "";
            border_width = 1.0;
            enabled = true;
            fill = "primary";
            id = "g4";
            members = [
              "notifications"
              "keyboard_layout"
              "network"
              "bluetooth"
              "volume"
              "lid-guard"
              "brightness"
              "battery"
            ];
            opacity = 0.40000000596046448;
            padding = 4.0;
            widget_spacing = 4;
          }
          {
            accordion = true;
            accordion_direction = "end";
            border = "tertiary";
            border_width = 1.0;
            enabled = true;
            fill = "on_primary";
            foreground = "primary";
            id = "g5";
            members = [
              "summary_2"
              "bar_12"
              "status_2"
              "status"
              "rebuild_status"
              "bar_13"
              "privacy"
              "status_6"
            ];
            opacity = 0.20000000298023224;
            padding = 8.0;
          }
          {
            accordion = false;
            accordion_direction = "end";
            border = "tertiary";
            border_width = 1.0;
            enabled = false;
            fill = "on_tertiary";
            foreground = "tertiary";
            id = "g1";
            members = [
              "widget_3"
              "cpu"
              "temp"
              "GPU"
              "ram"
              "SWAP"
              "status_4"
            ];
            opacity = 0.20000000298023224;
            padding = 8.0;
            radius = 8.0;
            widget_spacing = 8;
          }
          {
            accordion = false;
            accordion_direction = "end";
            border = "";
            border_width = 1.0;
            enabled = true;
            fill = "on_primary";
            id = "g6";
            members = [
              "tray"
              "widget_2"
              "bar_3"
              "warp"
              "bar_2"
            ];
            opacity = 0.10000000149011612;
            padding = 8.0;
            radius = 16.0;
          }
          {
            accordion = true;
            accordion_direction = "end";
            border_width = 1.0;
            enabled = false;
            fill = "on_primary";
            foreground = "primary";
            id = "g3";
            members = [
              "indicator"
              "bar_5"
              "omp-launcher"
            ];
            opacity = 0.099999994039535522;
            padding = 8.0;
            radius = 16.0;
          }
          {
            accordion = false;
            accordion_direction = "end";
            border = "tertiary";
            border_width = 1.0;
            enabled = true;
            fill = "on_tertiary";
            foreground = "tertiary";
            id = "g7";
            members = [
              "notifications"
              "bar_10"
              "network"
              "bluetooth"
              "volume"
              "lid_guard_2"
              "brightness"
              "battery"
              "disk"
              "cpu_freq"
            ];
            opacity = 0.15000000596046448;
            padding = 8.0;
            radius = 8.0;
          }
          {
            accordion = true;
            accordion_delay_ms = 225;
            accordion_direction = "end";
            accordion_duration = 225;
            border = "tertiary";
            border_width = 0.5;
            enabled = true;
            fill = "on_primary";
            foreground = "primary";
            id = "g9";
            members = [
              "cat_2"
              "cmd_runner_2"
              "widget_10"
              "widget_6"
              "status_3"
            ];
            opacity = 0.25;
            padding = 8.0;
          }
          {
            accordion = false;
            accordion_direction = "end";
            border = "tertiary";
            border_width = 1.0;
            enabled = true;
            fill = "on_primary";
            foreground = "primary";
            id = "g10";
            members = [
              "tray"
              "bar_7"
              "bar_11"
              "birdtray"
            ];
            opacity = 0.51999998092651367;
            padding = 8.0;
          }
          {
            accordion = true;
            accordion_direction = "end";
            border = "tertiary";
            border_width = 1.0;
            enabled = true;
            fill = "surface_container";
            foreground = "primary";
            id = "g11";
            members = [
              "lyrics_2"
              "widget_11"
            ];
            opacity = 1.0;
            padding = 6.0;
            radius = 8.0;
          }
          {
            accordion = true;
            accordion_direction = "end";
            border = "tertiary";
            border_width = 1.0;
            enabled = false;
            fill = "surface_container";
            foreground = "primary";
            id = "g12";
            members = [
              "current"
              "menubar"
              "network_2"
              "widget_4"
              "bar_8"
              "widget_7"
            ];
            opacity = 1.0;
            padding = 6.0;
            radius = 8.0;
          }
          {
            accordion = true;
            accordion_direction = "end";
            border = "tertiary";
            border_width = 1.0;
            enabled = true;
            fill = "surface_container";
            foreground = "primary";
            id = "g14";
            members = [
              "niri-media-idle"
              "bar_15"
              "launcher_2"
              "special-workspaces"
            ];
            opacity = 1.0;
            padding = 6.0;
            radius = 8.0;
          }
        ];
        capsule_radius = 8;
        capsule_thickness = 0.64999998919665813;
        center = [
          "group:g5"
          "group:g3"
          "clock"
          "group:g9"
          "group:g11"
        ];
        concave_edge_corners = false;
        contact_shadow = true;
        dead_zone.actions = {
          left = "desktop-widgets-toggle";
          scroll_down = "wallpaper-next";
          scroll_left = "media previous";
          scroll_right = "media next";
          scroll_up = "wallpaper-previous";
        };
        end = [
          "group:g10"
          "group:g7"
          "session"
          "group:g12"
        ];
        font_family = "SauceCodePro NFM";
        font_weight = 600;
        margin_ends = 45;
        padding = 16;
        radius = 40;
        radius_top_left = 10;
        radius_top_right = 10;
        start = [
          "workspaces"
          "menubar_2"
          "group:g1"
          "group:g2"
          "group:g14"
          "bar_16"
          "special_workspaces_2"
        ];
        thickness = 30;
        widget_spacing = 8;
      };
      order = [ "main" ];
    };
    battery.device."/org/freedesktop/UPower/devices/phone_dev_94_45_60_42_A7_99".warning_threshold = 10;
    bluetooth.connect_when_enabled = true;
    brightness = {
      enable_ddcutil = true;
      minimum_brightness = 0.0099999997764825821;
      sync_all_monitors = true;
    };
    calendar = {
      enabled = true;
      refresh_minutes = 240;
    };
    config_version = 20;
    control_center = {
      shortcuts = [
        {
          type = "wifi";
        }
        {
          type = "bluetooth";
        }
        {
          type = "caffeine";
        }
        {
          type = "power_profile";
        }
        {
          type = "vn1k/icons:shortcut";
        }
        {
          type = "session";
        }
      ];
      sidebar = "full";
      sidebar_section = "full";
    };
    desktop_widgets = {
      grid = {
        cell_size = 32;
        major_interval = 4;
        visible = true;
      };
      schema_version = 2;
      widget = {
        desktop-widget-0000000000000002 = {
          box_height = 128.0;
          box_width = 224.0;
          cx = 1760.9998779296875;
          cy = 303.50006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = -0.0;
          settings = {
            background = false;
            background_color = "secondary";
            background_opacity = 0.10000000000000001;
            color = "tertiary";
            color2 = "error";
            stat = "ram_pct";
            stat2 = "swap_pct";
          };
          type = "sysmon";
        };
        desktop-widget-0000000000000004 = {
          box_height = 128.0;
          box_width = 224.0;
          cx = 1760.9998779296875;
          cy = 150.50001525878906;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_color = "secondary";
            background_opacity = 0.10000000000000001;
            color = "tertiary";
            color2 = "error";
            stat = "cpu_usage";
            stat2 = "cpu_temp";
          };
          type = "sysmon";
        };
        desktop-widget-0000000000000006 = {
          box_height = 288.0;
          box_width = 640.0;
          cx = 1248.0;
          cy = 266.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.5;
          };
          type = "clock";
        };
        desktop-widget-0000000000000008 = {
          box_height = 256.0;
          box_width = 192.0;
          cx = 135.99998474121094;
          cy = 917.12493896484375;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = -0.0;
          settings = {
            background = false;
            background_opacity = 1.0;
            background_padding = 10;
            layout = "vertical";
          };
          type = "media_player";
        };
        desktop-widget-0000000000000009 = {
          box_height = 128.0;
          box_width = 224.0;
          cx = 1760.9998779296875;
          cy = 463.50006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_color = "secondary";
            background_opacity = 0.10000000000000001;
            color = "tertiary";
            color2 = "error";
            display = "graph";
            interface = "wlp0s20f3";
            network_speed_compact = false;
            stat = "net_rx";
            stat2 = "net_tx";
          };
          type = "sysmon";
        };
        desktop-widget-000000000000000b = {
          box_height = 160.0;
          box_width = 256.0;
          cx = 1427.9998779296875;
          cy = 479.50006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.089999999999999997;
          };
          type = "weather";
        };
        desktop-widget-000000000000000c = {
          box_height = 64.0;
          box_width = 160.0;
          cx = 1808.0;
          cy = 1022.5000610351562;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.33000000000000002;
            label_content = "time";
          };
          type = "clock";
        };
        desktop-widget-000000000000000d = {
          box_height = 192.0;
          box_width = 320.0;
          cx = 1504.0;
          cy = 958.5;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.29999999999999999;
          };
          type = "frai3mega/battery-graph:battery-graph-desktop";
        };
        desktop-widget-000000000000000e = {
          box_height = 128.0;
          box_width = 192.0;
          cx = 352.0;
          cy = 862.5;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.29999999999999999;
            fill_color = "primary";
            glyph = "cat";
            shadow = true;
          };
          type = "volume";
        };
        desktop-widget-000000000000000f = {
          box_height = 128.0;
          box_width = 160.0;
          cx = 112.0;
          cy = 131.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_color = "surface";
            background_opacity = 0.19;
            background_padding = 10;
            background_radius = 12;
            image_path = "/home/inti/Pictures/gifs/IMG_20250818_023426.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        desktop-widget-0000000000000010 = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 1208.6524658203125;
          cy = 945.12506103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.40000000000000002;
            image_path = "/home/inti/Pictures/gifs/1dTC.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        desktop-widget-0000000000000011 = {
          box_height = 192.0;
          box_width = 288.0;
          cx = 624.0;
          cy = 917.12493896484375;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.37;
            image_path = "/home/inti/Pictures/gifs/8Tvf.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        desktop-widget-0000000000000012 = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 855.33331298828125;
          cy = 266.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.27000000000000002;
            image_path = "/home/inti/Pictures/gifs/2zGr.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        desktop-widget-0000000000000013 = {
          box_height = 96.0;
          box_width = 192.0;
          cx = 314.33328247070312;
          cy = 110.50001525878906;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_color = "on_primary";
            background_opacity = 0.5;
            background_padding = 10;
          };
          type = "rylos/syncthing:desktop";
        };
        desktop-widget-0000000000000014 = {
          box_height = 192.0;
          box_width = 224.0;
          cx = 144.0;
          cy = 691.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.0;
            background_padding = 0;
            background_radius = 0;
            image_path = "/home/inti/Pictures/gifs/3ZvS.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        desktop-widget-0000000000000015 = {
          box_height = 96.0;
          box_width = 256.0;
          cx = 576.0;
          cy = 118.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            audio_spectrum = true;
            background = false;
            rave_mode = true;
            scale = 2.0;
            tappy_mode = true;
          };
          type = "rylos/tailnet:desktop";
        };
        desktop-widget-0000000000000016 = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 330.0;
          cy = 390.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_opacity = 0.29999999999999999;
          };
          type = "calendar";
        };
        desktop-widget-0000000000000017 = {
          box_height = 64.0;
          box_width = 224.0;
          cx = 1760.9998779296875;
          cy = 604.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            glyph = "heart";
            variant = "default";
          };
          type = "button";
        };
        desktop-widget-0000000000000018 = {
          box_height = 96.0;
          box_width = 192.0;
          cx = 352.0;
          cy = 990.50006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            glyph = "heart";
            variant = "default";
          };
          type = "button";
        };
        desktop-widget-0000000000000019 = {
          box_height = 96.0;
          box_width = 96.0;
          cx = 23.999984741210938;
          cy = 16.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings.background = false;
          type = "fel/agent-glow:glow";
        };
        desktop-widget-000000000000001a = {
          box_height = 160.0;
          box_width = 1216.0;
          cx = 896.0;
          cy = 691.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            apps = [
              "brave-origin"
              "Grayjay"
            ];
            background = false;
            grid_layout = false;
          };
          type = "yocraft/desktop-launcher:widget";
        };
        desktop-widget-000000000000001b = {
          box_height = 224.0;
          box_width = 256.0;
          cx = 608.0;
          cy = 652.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = -0.047999;
          settings = {
            background = false;
            key = "nota-1";
          };
          type = "remo/noctes:note";
        };
      };
      widget_order = [
        "desktop-widget-0000000000000002"
        "desktop-widget-0000000000000004"
        "desktop-widget-0000000000000006"
        "desktop-widget-0000000000000008"
        "desktop-widget-0000000000000009"
        "desktop-widget-000000000000000b"
        "desktop-widget-000000000000000c"
        "desktop-widget-000000000000000d"
        "desktop-widget-000000000000000e"
        "desktop-widget-000000000000000f"
        "desktop-widget-0000000000000010"
        "desktop-widget-0000000000000011"
        "desktop-widget-0000000000000012"
        "desktop-widget-0000000000000013"
        "desktop-widget-0000000000000014"
        "desktop-widget-0000000000000015"
        "desktop-widget-0000000000000016"
        "desktop-widget-0000000000000017"
        "desktop-widget-0000000000000018"
        "desktop-widget-0000000000000019"
        "desktop-widget-000000000000001a"
        "desktop-widget-000000000000001b"
      ];
    };
    dock = {
      auto_hide = true;
      background_opacity = 0.23999999463558197;
      border = "primary";
      border_width = 1.0;
      icon_size = 55;
      launcher_position = "start";
      magnification_scale = 1.3500000052154064;
      pinned = [
        "brave-origin"
        "com.mitchellh.ghostty"
        "org.gnome.Nautilus"
        "dev.zed.Zed"
        "tauonmb"
      ];
      reserve_space = false;
    };
    hot_corners = {
      bottom_left = {
        action = "command";
        command = "nirius move-to-current-workspace-or-spawn ";
      };
      enabled = true;
      top_right = {
        action = "command";
        command = "nirius scratchpad-show-all";
      };
    };
    idle = {
      behavior = {
        Idle = {
          action = "command";
          command = "notify-send \"hey, get back to work\"";
          enabled = true;
          timeout = 500.0;
        };
        lock = {
          action = "lock";
          enabled = true;
          timeout = 600.0;
        };
        lock-and-suspend = {
          action = "lock_and_suspend";
          enabled = false;
          timeout = 900.0;
        };
        screen-off = {
          action = "screen_off";
          enabled = true;
          resume_command = "notify-send \"i'm back!\"";
          timeout = 1200.0;
        };
      };
      behavior_order = [
        "Idle"
        "lock"
        "screen-off"
        "lock-and-suspend"
      ];
    };
    location.address = "Europe/Madrid";
    lockscreen = {
      allow_empty_password = true;
      blur_intensity = 0.34999999217689037;
      blurred_desktop = true;
      tint_intensity = 0.4999999888241291;
    };
    lockscreen_widgets = {
      enabled = true;
      grid = {
        cell_size = 16;
        major_interval = 4;
        visible = true;
      };
      schema_version = 2;
      widget = {
        "lockscreen-login-box@HDMI-A-1" = {
          box_height = 196.0;
          box_width = 810.0;
          cx = 960.0;
          cy = 898.0;
          output = "HDMI-A-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_color = "surface_container";
            background_opacity = 0.88;
            background_radius = 12.0;
            center_password_text = false;
            input_opacity = 1.0;
            input_radius = 6.0;
            layout = "regular";
            show_caps_lock = true;
            show_keyboard_layout = true;
            show_login_button = true;
            show_media = true;
            show_media_controls = true;
            show_password_reveal = true;
            show_session_buttons = true;
            show_unlock_hint = true;
            show_weather = true;
          };
          type = "login_box";
        };
        "lockscreen-login-box@eDP-1" = {
          box_height = 70.0;
          box_width = 384.0;
          cx = 959.9998779296875;
          cy = 936.25006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_color = "on_primary";
            background_opacity = 0.5;
            background_radius = 32.0;
            center_password_text = true;
            input_opacity = 0.0;
            input_radius = 8.0;
            layout = "compact";
            show_caps_lock = true;
            show_keyboard_layout = true;
            show_login_button = true;
            show_media = true;
            show_media_controls = true;
            show_password_reveal = true;
            show_session_buttons = true;
            show_unlock_hint = true;
            show_weather = true;
          };
          type = "login_box";
        };
        "lockscreen-login-box@winit" = {
          box_height = 196.0;
          box_width = 810.0;
          cx = 470.0;
          cy = 870.127685546875;
          output = "winit";
          placement_height = 1056.0;
          placement_width = 940.0;
          rotation = 0.0;
          settings = {
            background_color = "surface_container";
            background_opacity = 0.88;
            background_radius = 12.0;
            center_password_text = false;
            input_opacity = 1.0;
            input_radius = 6.0;
            layout = "regular";
            show_caps_lock = true;
            show_keyboard_layout = true;
            show_login_button = true;
            show_media = true;
            show_media_controls = true;
            show_password_reveal = true;
            show_session_buttons = true;
            show_unlock_hint = true;
            show_weather = true;
          };
          type = "login_box";
        };
        lockscreen-widget-0000000000000001 = {
          box_height = 224.0;
          box_width = 512.0;
          cx = 759.99993896484375;
          cy = 259.99996948242188;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings.background = false;
          type = "clock";
        };
        lockscreen-widget-0000000000000002 = {
          box_height = 208.0;
          box_width = 272.0;
          cx = 270.00003051757812;
          cy = 500.00006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            show_forecast = true;
          };
          type = "weather";
        };
        lockscreen-widget-0000000000000004 = {
          box_height = 144.0;
          box_width = 320.0;
          cx = 1659.9998779296875;
          cy = 470.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings.background_opacity = 0.33000000000000002;
          type = "media_player";
        };
        lockscreen-widget-0000000000000006 = {
          box_height = 48.0;
          box_width = 176.0;
          cx = 1112.499755859375;
          cy = 617.5001220703125;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_opacity = 0.64000000000000001;
            description = "no hagas nada malo, mkay?";
            opacity = 1.0;
            title = "Hello";
          };
          type = "label";
        };
        lockscreen-widget-0000000000000007 = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 862.49993896484375;
          cy = 697.5;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_opacity = 0.46000000000000002;
            image_path = "/home/inti/Pictures/cute-toons/frostleaf_blush_e-bushi_20250824233645.jpg";
            opacity = 1.0;
          };
          type = "sticker";
        };
        lockscreen-widget-0000000000000008 = {
          box_height = 336.0;
          box_width = 496.0;
          cx = 1559.9998779296875;
          cy = 810.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings.background_opacity = 0.62;
          type = "calendar";
        };
        lockscreen-widget-0000000000000009 = {
          box_height = 160.0;
          box_width = 240.0;
          cx = 239.99996948242188;
          cy = 936.25006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings.background_opacity = 0.57000000000000006;
          type = "frai3mega/battery-graph:battery-graph-desktop";
        };
        lockscreen-widget-000000000000000b = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 1657.4998779296875;
          cy = 217.50003051757812;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_opacity = 0.47000000000000003;
            image_path = "/home/inti/Pictures/cute-toons/malina_blush_mikatsu27_20250824233931.jpg";
            opacity = 1.0;
          };
          type = "sticker";
        };
        lockscreen-widget-000000000000000c = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 277.50003051757812;
          cy = 217.50003051757812;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_opacity = 0.53000000000000003;
            image_path = "/home/inti/Pictures/cute-toons/ramona_blush_sema_(vivaviva_02)_20250824234436.jpg";
            opacity = 1.0;
          };
          type = "sticker";
        };
        lockscreen-widget-000000000000000d = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 1359.9998779296875;
          cy = 493.20651245117188;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            image_path = "/home/inti/Pictures/gifs/IMG_20250818_023426.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        lockscreen-widget-000000000000000e = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 222.49998474121094;
          cy = 730.31268310546875;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_opacity = 0.31;
            image_path = "/home/inti/Pictures/gifs/8Jlp.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        lockscreen-widget-000000000000000f = {
          box_height = 144.0;
          box_width = 144.0;
          cx = 1092.4998779296875;
          cy = 737.5;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_opacity = 0.28999999999999998;
            image_path = "/home/inti/Pictures/gifs/8DGv.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        lockscreen-widget-0000000000000010 = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 1399.9998779296875;
          cy = 217.50003051757812;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background_opacity = 0.37;
            image_path = "/home/inti/Pictures/gifs/8UYb.gif";
            opacity = 1.0;
          };
          type = "sticker";
        };
        lockscreen-widget-0000000000000011 = {
          box_height = 224.0;
          box_width = 944.0;
          cx = 859.5;
          cy = 412.0;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = false;
            background_color = "outline_variant";
            background_opacity = 0.0;
            background_padding = 11;
            description = "";
            opacity = 1.0;
            title = "Vuelvo pronto";
          };
          type = "label";
        };
        lockscreen-widget-0000000000000012 = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 1164.4998779296875;
          cy = 481.00006103515625;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          settings = {
            background = true;
            background_opacity = 0.35000000000000003;
            description = "(mensaje statico)";
            shadow = true;
            title = "";
          };
          type = "label";
        };
        lockscreen-widget-0000000000000013 = {
          box_height = 0.0;
          box_width = 0.0;
          cx = 576.0;
          cy = 697.5;
          output = "eDP-1";
          placement_height = 1080.0;
          placement_width = 1920.0;
          rotation = 0.0;
          type = "remo/noctes:note";
        };
      };
      widget_order = [
        "lockscreen-login-box@winit"
        "lockscreen-login-box@HDMI-A-1"
        "lockscreen-login-box@eDP-1"
        "lockscreen-widget-0000000000000001"
        "lockscreen-widget-0000000000000002"
        "lockscreen-widget-0000000000000004"
        "lockscreen-widget-0000000000000006"
        "lockscreen-widget-0000000000000007"
        "lockscreen-widget-0000000000000008"
        "lockscreen-widget-0000000000000009"
        "lockscreen-widget-000000000000000b"
        "lockscreen-widget-000000000000000c"
        "lockscreen-widget-000000000000000d"
        "lockscreen-widget-000000000000000e"
        "lockscreen-widget-000000000000000f"
        "lockscreen-widget-0000000000000010"
        "lockscreen-widget-0000000000000011"
        "lockscreen-widget-0000000000000012"
        "lockscreen-widget-0000000000000013"
      ];
    };
    notification = {
      background_opacity = 0.80999998189508915;
      border_color = "primary";
      border_width = 2.0;
      filter = {
        filter = {
          allow_permanent = false;
          allowed_urgencies = [ "critical" ];
          bypass_dnd = false;
          enabled = true;
          match = "noctalia";
          match_content = "Lid Guard";
          play_sound = false;
          save_history = false;
          show_toast = false;
        };
        filter-2 = {
          allow_permanent = false;
          allowed_urgencies = [ "low" ];
          bypass_dnd = false;
          enabled = true;
          match = "tauon";
          play_sound = false;
          save_history = false;
          show_toast = false;
        };
      };
      filter_order = [
        "filter"
        "filter-2"
      ];
      follow_focused_output = true;
      max_visible = 2;
      offset_x = 30;
      offset_y = 10;
      width = 500;
    };
    osd = {
      offset_y = 10;
      orientation = "vertical";
      position_vertical = "top_left";
    };
    plugin_settings = {
      "alexander/screen-toolkit".panel_position = "auto";
      "amancode22/global-menu".show_app_name = false;
      "aristides/udiskie".manager_position = "center";
      "arrifat346afs/systempulse" = {
        panel_background_opacity = 0.48999999999999999;
        panel_placement = "floating";
      };
      "avivbintangaringga/nix-monitor" = {
        clean_command = "nh clean all";
        panel_card_opacity = 10;
      };
      "demencia89/androidconnect".panel_placement = "floating";
      "faminec/lyrics-carousel".active_scale = 1.2;
      "h465855hgg/lyrics" = {
        double_line = false;
        lyrics_offset_ms = 300;
        marquee_speed = 20;
        max_chars = 10;
        player_allowlist = [ "*" ];
        selector_placement = "floating";
        show_romanization = true;
        show_translation = false;
        translation_language = "en";
      };
      "icefish/phone-connect" = {
        custom_image = "/home/inti/Pictures/cute-toons/frostleaf_blush_e-bushi_20250824233645.jpg";
        details_floating_position = "auto";
        details_open_near_click = false;
        details_widget_open_near_click = false;
        device_alias = "Pixel 8";
        panel_placement = "floating";
      };
      "icefish/phone-operate" = {
        battery_display = "percent";
        migrated_notice = "123";
      };
      "imjustdoingmypart/niri-animations" = {
        include_prefix = "./animations";
        presets_dir = "/home/inti/.config/niri/animations";
        reload_command = "niri msg action load-config-file";
        target_file = "/home/inti/.config/niri/animations.kdl";
      };
      "inti/quickask" = {
        endpoint = "http://127.0.0.1:8000/v1/chat/completions";
        follow_up = true;
        model = "longcat-2.5-free";
        panel_position = "auto";
        provider = "openai-compatible";
      };
      "inti/unit-status".unit = "nixos-rebuild-agent.service";
      "ishan0121/wallpaper-deck" = {
        wallhaven_api_key = "8U6Tnpccq6vmwMeCoCnZtDfV53iodtEX";
        wallhaven_download_dir = "~/Pictures/Wallpapers";
        wallhaven_hires_preview = true;
      };
      "kenn/keybind-cheatsheet" = {
        hyprland_config = "";
        hyprland_lua_config = "";
        hyprland_parser = "conf";
        mango_config = "";
        show_actions = true;
        show_undescribed = false;
      };
      "levi/warp".panel_placement = "floating";
      "miixz/reaction" = {
        sticker_dir = "/home/inti/Pictures/gifs";
        sticker_path = "/home/inti/Pictures/gifs/1dTC.gif";
      };
      "mindnbytes/nix-status" = {
        flake_dir = "/home/inti/my-little-flake";
        nixos_configuration = "";
        use_themed_logos = true;
      };
      "nightwatch75/file-search" = {
        max_results = 100;
        panel_position = "top_right";
        show_hidden = true;
      };
      "noctalia/mpvpaper" = {
        picker_position = "center";
        run_as_systemd = true;
        video_directory = "/home/inti/Videos";
      };
      "noctalia/wallhaven" = {
        api_key = "8U6Tnpccq6vmwMeCoCnZtDfV53iodtEX";
        browser_open_near_click = true;
        browser_placement = "attached";
        download_dir = "/home/inti/Pictures/Wallpapers";
      };
      "nomadcxx/gslapper".video_directory = "/home/inti/Downloads";
      "rylos/syncthing".notify_events = false;
      "umedbazarov/crashes".terminal_cmd = "ghostty -e";
      "weinguyen/opencode-companion" = {
        panel_mode = "fill_right";
        server_mode = "external";
        server_url = "http://127.0.0.1:3000";
        show_reasoning = true;
        ui_mode = "full";
      };
      "yocraft/qrcode" = {
        keep_on_close = true;
        panel_open_near_click = true;
        panel_position = "auto";
      };
    };
    plugins = {
      enabled = [
        "noctalia/bongocat"
        "noctalia/notes"
        "dunarand/bookmarks"
        "yuuto/calculator"
        "nightwatch75/file-search"
        "8bury/lid-guard"
        "aristides/udiskie"
        "cleboost/ssh-launcher"
        "imjustdoingmypart/niri-animations"
        "noctalia/mpvpaper"
        "noctalia/wallhaven"
        "cleboost/zed-provider"
        "h465855hgg/lyrics"
        "rylos/syncthing"
        "raycursive/niri-displays"
        "weinguyen/shell-command"
        "tmelik/system-monitor"
        "alexander/screen-toolkit"
        "nocode-96/cmd-runner"
        "liamwh/emoji-picker"
        "tiobaka/vm-manager"
        "knyrps/nix-search"
        "ahmedhossamdev/reading-list"
        "srounce/systemd"
        "mindnbytes/nix-status"
        "davemhammer/gocryptfs"
        "davemhammer/tailscale"
        "dmopp/settings-to-nix"
        "levi/warp"
        "demencia89/androidconnect"
        "luochen1990/niri-ribbon"
        "inti/unit-status"
        "inti/quickask"
        "muhammadessam/network-control"
        "inti/birdtray"
        "inti/rebuild-status"
        "rylos/tailnet"
        "kaler/synced-lyrics"
        "ishan0121/wallpaper-deck"
        "snowballons/grabit"
        "amancode22/global-menu"
        "prponkshe/umbriel-displays"
        "yocraft/qrcode"
        "tranzem/media-lyrics"
        "omerfuyar/process-manager"
        "yocraft/custom-shortcut"
        "thaer99ob/default-apps"
        "icefish/phone-connect"
        "goldesquemoon/screen-mirror"
        "lowcache/dropkitty"
        "soulmanyes/workspace-restore"
        "faminec/lyrics-carousel"
        "rylos/usb-manager"
        "mhdomer/kumacat"
        "nickh/maildir"
        "johnnyp0t/niri-workspace-stack"
        "faminec/terminal-widgets"
        "zhangdm-520/niri-media-idle"
        "yuki/lunar-workspaces"
        "davemhammer/obsidian"
        "tordex/stdout"
        "notfinaldev/web-search"
        "dotnetrob/cat"
        "pk/geoip-monitor"
        "pulser/hover-widgets"
        "jamesfeeder/special-workspaces"
        "baizhu/input-echo-bar"
        "umedbazarov/webapp-maker"
      ];
      source = [
        {
          kind = "git";
          location = "https://github.com/noctalia-dev/official-plugins";
          name = "official";
        }
        {
          kind = "git";
          location = "https://github.com/noctalia-dev/community-plugins";
          name = "community";
        }
        {
          kind = "path";
          location = "/home/inti/my-little-flake/home-manager/config/plugins";
          name = "local";
        }
      ];
    };
    shell = {
      app_icon_color = "primary";
      external_ip_enabled = true;
      font_family = "SauceCodePro Nerd Font Mono";
      greeter_sync.auto_sync = true;
      lang = "en";
      launch_apps_as_systemd_services = true;
      launcher = {
        app_grid = true;
        auto_paste = "ctrl_shift_v";
        category_icons_only = true;
        fetch_exchange_rates = false;
        pinned = [
          "brave-origin"
          "tauonmb"
          "org.keepassxc.KeePassXC"
          "Grayjay"
          "dev.zed.Zed"
        ];
        show_app_actions = true;
        width = 720;
      };
      niri_overview_close_on_launch_enabled = true;
      niri_overview_type_to_launch_enabled = true;
      panel = {
        border_color = "primary";
        border_width = 3.0;
        clipboard_position = "center";
        control_center_placement = "floating";
        list_item_background = true;
        open_near_click_clipboard = true;
        open_near_click_control_center = true;
        open_near_click_session = true;
        open_near_click_wallpaper = true;
        shadow = false;
        transparency_mode = "glass";
        wallpaper_placement = "floating";
        wallpaper_position = "center";
      };
      panel_anchor_bar = "main";
      password_style = "random";
      polkit_agent = true;
      screen_corners.enabled = true;
      screen_time_enabled = true;
      session = {
        grid = true;
        grid_columns = 1;
      };
      settings_expand_all_groups = true;
      settings_window_translucent = true;
      window_switcher = {
        current_workspace_only = true;
        mru = true;
      };
    };
    system.monitor = {
      cpu_poll_seconds = 10;
      disk_poll_seconds = 50;
      gpu_poll_seconds = 25;
      memory_poll_seconds = 10;
      network_poll_seconds = 15;
    };
    theme = {
      builtin = "Ayu";
      community_palette = "Neon Surf";
      custom_palette = "stylix";
      mode = "dark";
      shell_mode = "dark";
      source = "custom";
      templates = {
        builtin_ids = [
          "alacritty"
          "btop"
          "gtk3"
          "gtk4"
          "ghostty"
          "kcolorscheme"
          "kitty"
          "niri"
          "qt"
          "scroll"
          "starship"
          "sway"
          "wezterm"
        ];
        community_ids = [
          "driftwm"
          "neovim"
          "vscode"
          "zed"
          "prismlauncher"
          "fuzzel"
          "vicinae"
          "fastfetch"
          "obs"
          "zellij"
          "papirus-icons"
          "snappy-switcher"
          "bat"
          "lazygit"
          "yazi"
        ];
        enable_builtin_templates = false;
        enable_community_templates = false;
      };
      wallpaper_scheme = "m3-fruit-salad";
    };
    wallpaper = {
      automation = {
        enabled = false;
        interval_seconds = 180;
        pause_on_fullscreen = true;
        recursive = true;
      };
      directory = "/home/inti/Pictures/Wallpapers";
      directory_dark = "/home/inti/Pictures/Wallpapers";
      directory_light = "/home/inti/Pictures/Wallpapers";
      edge_smoothness = 0.69999998435378075;
      favorite = [
        {
          custom_palette = "stylix";
          palette_source = "custom";
          path = "/home/inti/Pictures/Wallpapers/wallhaven-k7wor1.jpg";
          theme_mode = "dark";
        }
        {
          path = "/home/inti/Pictures/Wallpapers/wallhaven-k8d761.png";
          theme_mode = "auto";
        }
        {
          path = "/home/inti/Pictures/Wallpapers/wallhaven-1kpq61.png";
          theme_mode = "auto";
        }
      ];
      fill_color = "surface";
      monitor.eDP-1.fill_color = "surface";
      transition_on_startup = true;
    };
    weather.refresh_minutes = 60;
    widget = {
      GPU = {
        stat = "gpu_usage";
        type = "sysmon";
      };
      SWAP = {
        stat = "swap_pct";
        type = "sysmon";
      };
      active_window = {
        actions.left = "desktop-widgets-show";
        capsule_border = "secondary";
        capsule_fill = "primary";
        capsule_foreground = "tertiary";
        capsule_opacity = 0.0;
        capsule_padding = 5;
        capsule_radius = 8;
        max_length = 100;
        min_length = 100;
        show_empty_label = true;
        title_scroll = "on_hover";
      };
      audio_visualizer = {
        bands = 59;
        width = 857;
      };
      bar = {
        max_bar_length = 20;
        scale = 1.25;
        type = "yuuto/calculator:bar";
      };
      bar_10 = {
        icon_color = "tertiary";
        show_resolution = false;
        type = "raycursive/niri-displays:bar";
      };
      bar_11.type = "rylos/syncthing:bar";
      bar_12.type = "demencia89/androidconnect:bar";
      bar_13.type = "rylos/usb-manager:bar";
      bar_15.type = "rylos/usb-manager:bar";
      bar_16.type = "soulmanyes/workspace-restore:bar";
      bar_2 = {
        color = "tertiary";
        icon_color = "tertiary";
        show_resolution = false;
        type = "raycursive/niri-displays:bar";
      };
      bar_3.type = "rylos/syncthing:bar";
      bar_4 = {
        enabled = false;
        type = "noctalia/wallpaper_depth:bar";
      };
      bar_5.type = "hy4ri/herdr:bar";
      bar_6.type = "ishan0121/wallpaper-deck:bar";
      bar_7 = {
        color = "primary";
        icon_color = "primary";
        show_count = false;
        type = "rylos/tailnet:bar";
      };
      bar_8.type = "prponkshe/umbriel-displays:bar";
      battery = {
        capsule = true;
        capsule_fill = "primary";
        color = "on_surface";
        device = "/org/freedesktop/UPower/devices/battery_BAT0";
        icon_color = "on_surface";
        peek = true;
      };
      bluetooth = {
        capsule_radius = "auto";
        show_label = false;
      };
      brightness.show_label = false;
      cat_2 = {
        audio_spectrum = true;
        font_scale = 1.3;
        input_devices = [ "/dev/input/by-id/*-event-*" ];
        rave_mode = true;
        scale = 1.3;
        tappy_mode = true;
        type = "noctalia/bongocat:cat";
      };
      clock = {
        actions = {
          left = "panel-toggle control-center";
          right = "panel-toggle umedbazarov/crashes:panel";
        };
        anchor = true;
        capsule_border = "tertiary";
        capsule_opacity = 0.20000000000000001;
        capsule_padding = 20;
        capsule_radius = "auto";
        scale = 1.1000000000000001;
        scroll_repeat = "steps";
        timezone = "Europe/Madrid";
      };
      birdtray = {
        type = "inti/birdtray:bar";
      };
      cmd_runner_2 = {
        color = "primary";
        icon_color = "primary";
        show_label = false;
        type = "nocode-96/cmd-runner:cmd-runner";
      };
      cpu = {
        stat = "cpu_usage";
        type = "sysmon";
      };
      cpu_freq = {
        stat = "cpu_freq";
        type = "sysmon";
      };
      current.type = "thaer99ob/default-apps:current";
      disk = {
        stat = "disk_used_pct";
        type = "sysmon";
      };
      indicator.type = "fel/agent-glow:indicator";
      keyboard_layout.show_glyph = false;
      launcher = {
        capsule = true;
        capsule_opacity = 0.0;
        capsule_padding = 3;
        capsule_radius = 8;
        enabled = true;
      };
      launcher_2.type = "faminec/terminal-widgets:launcher";
      lid-guard = {
        capsule = true;
        capsule_border = "primary";
        capsule_fill = "on_primary";
        capsule_foreground = "primary";
        capsule_opacity = 0.95000000000000007;
        color = "secondary";
        icon_color = "on_primary";
        type = "8bury/lid-guard:lid-guard";
      };
      lid_guard_2.type = "8bury/lid-guard:lid-guard";
      lyrics = {
        anchor = true;
        type = "h465855hgg/lyrics:lyrics";
      };
      lyrics_2 = {
        force_karaoke = true;
        max_lines = 2;
        scale = 0.69999999999999996;
        secondary_line_mode = "romanization";
        settings_page = "karaoke";
        show_glyph = true;
        show_romanization = true;
        type = "h465855hgg/lyrics:lyrics";
      };
      media = {
        art_size = 18;
        hide_when_no_media = true;
        max_length = 168;
        min_length = 79;
        title_scroll = "on_hover";
      };
      menubar.type = "amancode22/global-menu:menubar";
      menubar_2 = {
        bar_max_width = 200;
        capsule = false;
        max_menus = 4;
        type = "amancode22/global-menu:menubar";
      };
      mpvpaper.type = "noctalia/mpvpaper:mpvpaper";
      network = {
        show_label = false;
        show_vpn_label = true;
      };
      network_2.type = "muhammadessam/network-control:network";
      niri-media-idle.type = "zhangdm-520/niri-media-idle:niri-media-idle";
      notifications.actions.right = "notification-dnd-toggle";
      omp-launcher.type = "emiliovenegas/omp-launcher:omp-launcher";
      privacy.hide_inactive = true;
      ram = {
        stat = "ram_pct";
        type = "sysmon";
      };
      session = {
        anchor = true;
        font_weight = 400;
      };
      special-workspaces.type = "jamesfeeder/special-workspaces:special-workspaces";
      special_workspaces_2.type = "jamesfeeder/special-workspaces:special-workspaces";
      status = {
        capsule = false;
        hide_when_empty = true;
        type = "aristides/udiskie:status";
      };
      status_2.type = "icefish/phone-operate:status";
      rebuild_status.type = "inti/rebuild-status:bar";
      status_3 = {
        capsule = false;
        type = "tiobaka/vm-manager:status";
      };
      status_4.type = "mindnbytes/nix-status:status";
      status_6.type = "mindnbytes/nix-status:status";
      summary_2 = {
        actions.right = "exec btop-pane";
        activity_color = "tertiary";
        show_cpu_details_in_tooltip = true;
        show_download = false;
        show_separators = false;
        show_upload = false;
        type = "tmelik/system-monitor:summary";
      };
      sysmon.stat = "cpu_temp";
      taskbar = {
        group_by_workspace = true;
        show_active_indicator = false;
      };
      temp = {
        stat = "cpu_temp";
        type = "sysmon";
      };
      toggle = {
        enabled = false;
        type = "0lucasmatheus/awwwall:toggle";
      };
      tray = {
        anchor = false;
        capsule = false;
        detached_panel = true;
        drawer = true;
        match_adjacent_spacing = false;
        pinned = [
          "Syncthing Tray"
          "systray_664600"
          "udiskie"
          "Anywherelan"
          "Element * | pak-matrix"
          "tray-icon tray app main"
          "nym-vpn-app"
        ];
      };
      volume = {
        actions = {
          scroll_down = "volume-down";
          scroll_up = "volume-up";
        };
        show_label = false;
      };
      wallhaven.type = "noctalia/wallhaven:wallhaven";
      wallpaper = {
        actions = {
          back = "exec noctalia-wallpaperctl delete-current";
          middle = "settings-open-widget";
          right = "exec noctalia-wallpaperctl toggle";
        };
        capsule = false;
        capsule_border = "surface";
      };
      warp.type = "levi/warp:warp";
      widget.type = "blackbartblues/audio-switcher:widget";
      widget_10.type = "snowballons/grabit:widget";
      widget_11.type = "faminec/lyrics-carousel:widget";
      widget_2.type = "weinguyen/opencode-companion:widget";
      widget_3 = {
        icon_only = true;
        type = "weinguyen/procmon:widget";
      };
      widget_4.type = "yocraft/qrcode:widget";
      widget_6.type = "alexander/screen-toolkit:widget";
      widget_7.type = "omerfuyar/process-manager:widget";
      workspaces = {
        active_pill_size = 2.5;
        capsule = false;
        capsule_opacity = 0.0;
        capsule_padding = 0;
        capsule_radius = "auto";
        empty_color = "#F9E9B4";
        focused_color = "#82ECFF";
        focused_output_only = true;
        hide_when_empty = true;
        inactive_pill_size = 1.1000000000000001;
        max_label_chars = 5;
        occupied_color = "#F368FF";
        show_labels = false;
        style = "focus_hint";
        urgent_color = "#FF0000";
      };
    };
  };
  settingsToml = (pkgs.formats.toml { }).generate "noctalia-settings.toml" settings;
in
(pkgs.writeShellScriptBin "noctalia-restore-settings" ''
  set -eu
  PATH=${pkgs.coreutils}/bin:$PATH
  if [ -n "''${NOCTALIA_STATE_HOME:-}" ]; then
    dir="$NOCTALIA_STATE_HOME/noctalia"
  elif [ -n "''${XDG_STATE_HOME:-}" ]; then
    dir="$XDG_STATE_HOME/noctalia"
  else
    dir="$HOME/.local/state/noctalia"
  fi
  mkdir -p "$dir"
  if [ -e "$dir/settings.toml" ]; then
    backup="$dir/settings.toml.bak-$(date +%Y%m%d-%H%M%S)"
    cp "$dir/settings.toml" "$backup"
    echo "Previous settings saved to $backup"
  fi
  tmp=$(mktemp "$dir/.settings.toml.XXXXXX")
  cat ${settingsToml} > "$tmp"
  chmod 644 "$tmp"
  mv "$tmp" "$dir/settings.toml"
  # Skip the first-run wizard; it would write its own choices over the restored ones.
  touch "$dir/.setup-complete"
  echo "Noctalia settings restored to $dir/settings.toml."
  echo "Restart Noctalia so it installs the plugins from the restored settings."
'')
// {
  inherit settings;
}
