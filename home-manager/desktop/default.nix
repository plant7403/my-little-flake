{ pkgs, ... }:
{
  imports = [
    ./easyeffects.nix
    ./extensions.nix
    ./firefox.nix
    ./ffpwa.nix
    ./ghostty.nix
    ./icon-backfills.nix
    ./obsidian.nix
    ./chromium.nix
    ./thunderbird.nix
    ./keepassxc.nix
    ./element.nix
    ./ntfy-status.nix
    ./freetube.nix
    ./rbw.nix
    ./niri-wallpaper-watcher.nix
  ];
}
