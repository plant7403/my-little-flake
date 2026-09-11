{
  pkgs,
  inputs,
  lib,
  ...
}:
{
  imports = [
    ./home.nix
    ./niri.nix
    ./noctalia.nix
    ./bt_lock.nix
    ./lock-agent.nix
    ./deskmat.nix
  ];

  # Heavy apps removed from declarative closure — install imperatively:
  #   nix profile install nixpkgs#krita  (or flatpak install org.kde.krita)
  #   nix profile install nixpkgs#thunderbird
  #   nix profile install nixpkgs#thunderbird-cli
  #   nix profile install nixpkgs#dbeaver-bin
  #   nix profile install nixpkgs#signal-desktop
  # Restored 2026-09-04 (no user-level copy found): rnote, mpvpaper.
  # thunderbird stays via programs.thunderbird (desktop/thunderbird.nix);
  # ffmpeg stays imperative (already in ~/.nix-profile).

  home.packages =
    with pkgs;
    [
      #ardour
      #guitarix
      #godot_4
      #flatpak
      #blender
      # clapper
      udiskie
      #inkscape
      nixpkgs-fmt
      nixfmt
      #libreoffice
      # pkgs.gst_all_1.gst-plugins-base
      # pkgs.gst_all_1.gst-plugins-good
      # pkgs.gst_all_1.gst-plugins-bad
      # pkgs.gst_all_1.gst-plugins-ugly
      # pkgs.gst_all_1.gst-plugins-rs
      rnote
      mpvpaper
      #bitwarden-desktop

      #gnome-boxes
      #gnome-decoder

      #libresprite
      #pixelorama

      #sptlrx # add ff extention
      #bustle
      #sushi
      swaybg # wallpaper
      xwayland-satellite # xwayland support
      cliphist
      snip # opencode-snip: reduce shell output in LLM context
    ]
    ++ [
      inputs.cheatbind.packages.x86_64-linux.default
    ];

  services.wluma.enable = true;
  services.wluma.systemd.enable = true;
  services.wluma.settings = { };

  # services.wluma.package
  services.wluma.systemd.target = "graphical.target";
  xdg.portal.config.niri = {
    "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ]; # or "kde"
  };

  services.kdeconnect.enable = true;

  # Palette comes from stylix metheme (modules/nixos/stylix.nix). Only
  # background/foreground/opacity are forced manually on top for the
  # transparent look.
  stylix.targets.alacritty.enable = true;
  programs.alacritty.enable = true; # Mod+T launches Alacritty (Ghostty kept as fallback)
  programs.alacritty = {
    settings = {
      # Match ghostty.nix: background #000000, foreground #fafafa, opacity 0.45, padding 15
      font.size = 12;
      colors.primary = {
        background = lib.mkForce "#000000";
        foreground = lib.mkForce "#fafafa";
      };
      keyboard = {
        bindings = [
          {
            chars = "\\u000c";
            key = "K";
            mods = "Control";
          }
        ];
      };
      window = {
        opacity = lib.mkForce 0.45;
        padding = {
          x = 15;
          y = 15;
        };
        dynamic_padding = true;
        dimensions = {
          columns = 200;
          lines = 3;
        };
      };
    };
  };
  programs.fuzzel.enable = true; # Super+D in the default setting (app launcher)
  services.mako.enable = true; # notification daemon
  services.mako.settings = {
    "actionable=true" = {
      anchor = "top-left";
    };
    actions = true;
    anchor = "top-right";
    # background-color = "#000000";
    # border-color = "#FFFFFF";
    # border-radius = 0;
    default-timeout = 3;
    # font = "monospace 10";
    height = 75;
    width = 250;
    icons = true;
    ignore-timeout = false;
    layer = "top";
    margin = 10;
    markup = true;
  };
  services.udiskie = {
    enable = true;
    settings = {
      program_options = {
        file_manager = "${pkgs.nemo-with-extensions}/bin/nemo";
        udisks_version = 2;
      };
    };
  };

  home.persistence."/persist" = {
    directories = [
    ];
    files = [
    ];
  };
}
