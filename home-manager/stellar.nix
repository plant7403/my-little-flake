{
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ./home.nix
    ./niri.nix
    ./noctalia.nix
    ./desktop/btop-pane.nix
    ./bt_lock.nix
    ./lock-agent.nix
    ./deskmat.nix
    ./pocket-id.nix
    ./tern-plugins.nix
  ];

  # Heavy apps removed from declarative closure — install imperatively:
  #   nix profile install nixpkgs#krita  (or flatpak install org.kde.krita)
  #   nix profile install nixpkgs#thunderbird
  #   nix profile install nixpkgs#thunderbird-cli
  #   nix profile install nixpkgs#dbeaver-bin
  #   nix profile install nixpkgs#signal-desktop
  # Restored 2026-09-04 (no user-level copy found): rnote, mpvpaper.
  # mpv added 2026-11-22: declarative, replaces the broken 0.41 profile pin.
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
      mpv
      vlc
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

  # my-little-flake-y33: palette AND opacity come from the stylix metheme
  # (modules/nixos/stylix.nix, dark-first) via the alacritty target — no
  # hardcoded theme values here, so contrast follows the system like every
  # other app. Only font/padding/dimensions/keyboard are set manually.
  stylix.targets.alacritty.enable = true;
  programs.alacritty.enable = true; # Mod+T launches Alacritty
  programs.alacritty = {
    settings = {
      font.size = pkgs.lib.mkForce 11;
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
  # Alacritty implements no image protocol, so omp (inside herdr) can never
  # show pictures there. kitty speaks the kitty graphics protocol, which herdr
  # forwards to its outer terminal. Mod+T launches kitty; alacritty stays for
  # the btop pane / window-info popups. Palette+opacity again via stylix.
  stylix.targets.kitty.enable = true;
  programs.kitty = {
    enable = true;
    settings = {
      font_size = 11;
      window_padding_width = 15;
      confirm_os_window_close = 0;
    };
    keybindings."ctrl+k" = "send_text all \\x0c"; # form feed, as in alacritty
  };
  programs.fuzzel.enable = true; # Super+D in the default setting (app launcher)
  # Noctalia owns notifications (its built-in notification daemon claims
  # org.freedesktop.Notifications and keeps toasts + history in the bar).
  # Do NOT re-enable services.mako here: while mako runs it holds the
  # notification bus name, so noctalia's daemon never claims it and the
  # bar widget/history stays empty (seen 2026-11-13).
  services.udiskie = {
    enable = true;
    settings = {
      program_options = {
        file_manager = "${
          pkgs.nemo-with-extensions.override { extensions = [ pkgs.nemo-fileroller ]; }
        }/bin/nemo";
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
