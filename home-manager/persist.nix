{
  home.persistence."/persist" = {
    # blocksort
    directories = [

      ".cache/thumbnails"
      ".local/share/keyrings"

      ".config/Bitwarden"
      ".config/Signal"
      ".local/share/DBeaverData"
      ".local/share/Steam"

      "Bitwig Studio"
      ".BitwigStudio"

      ".config/paperwm"
      ".local/share/gnome-shell/extensions/pingbot@gudlenieks.lv"

      "VirtualBox VMs"
      ".config/VirtualBox/"
      ".local/share/PrismLauncher"
      "Downloads"

      "Projects"
      "Pak-Unity"

      # opencode state (db 324M+WAL, cache) - prevents wipe on btrfs rollback (issue my-little-flake-733)
      ".local/share/opencode"
      ".cache/opencode"
      ".local/state/opencode"
      ".config/opencode"

      # niri/noctalia (issue my-little-flake-8hn)
      ".config/niri"
      ".config/noctalia"
      ".local/state/noctalia"
      ".local/share/niri"

      # zed/easyeffects (thunderbird already in desktop/thunderbird.nix)
      ".config/zed"
      ".local/share/zed"
      ".config/FreeTube"
      ".local/share/firefoxpwa"

    ];
    # blocksort
    files = [

      #".screenrc"

      # ".z"

      # ".config/chromium/NativeMessagingHosts"

      #".nix-defexpr/channels_root"

      #".nix-defexpr/channels"
    ];
  };
}
