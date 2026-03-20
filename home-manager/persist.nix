{
  home.persistence."/persist" = {
    # blocksort
    directories = [

      ".cache/thumbnails"
      ".config/.mozilla/thunderbird"
      ".config/Element"
      ".config/keepassxc"

      ".config/paperwm"
      ".config/rbw"
      ".config/Signal"

      ".config/VSCodium/User"
      ".DecSync"
      ".gnupg"
      ".librewolf/default"
      ".local/share/direnv"
      ".local/share/keyrings"
      ".local/share/rbw"
      ".local/share/zsh"
      ".local/state/syncthing"
      ".local/share/DBeaverData"

      ".radicle"

      ".Secretprograms.direnv = {
    #config = "
      true
      ";
    enable = true;
    enableZshIntegration = true;
    mise.enable = true;
    nix-direnv.enable = true;
    silent = true;
    #stdlib = "
      true
      ";
  };

  programs.direnv-instant.enable = true;"
      ".ssh"
      "42"
      #".steam"

      ".thunderbird"

      "DCIM"
      "Documents"
      "Downloads"
      "Music"
      "my-little-flake"
      "Pak-Unity"
      "Pictures"
      "Campus"

      "Bitwig Studio"
      ".BitwigStudio"
      "Projects"
      "Sync"
      "VirtualBox VMs"

      ".local/share/gnome-shell/extensions/pingbot@gudlenieks.lv"
      ".local/share/Steam"

      ".config/Bitwarden"
      ".config/easyeffects"
      #{
      #  directory = ".local/share/Steam/userdata";

      #}
      # ".cache/nix-index"

      #".config/gsconnect"
      #".config/zsh"

      #".local/state"
      #".steam"

    ];
    # blocksort
    files = [
      ".cache/keepassxc/keepassxc.ini"

      ".config/sops/age/keys.txt"
      ".config/syncthingtray.ini"
      ".screenrc"

      ".z"
      /*
        ".config/distrobox/containers.ini"
        ".config/distrobox/distrobox.conf"
      */

      # ".config/chromium/NativeMessagingHosts"

      # ".mozilla/native-messaging-hosts/org.keepassxc.keepassxc_browser.json"
      #".nix-defexpr/channels_root"

      #".nix-defexpr/channels"
    ];
  };
}
