{ pkgs, ... }:
{
  imports = [
    ./easyeffects.nix
    ./extensions.nix
    ./firefox.nix
    ./ffpwa.nix
    # ./vscode.nix
    ./ghostty.nix
    ./icon-backfills.nix
    ./obsidian.nix
    ./chromium.nix
    ./thunderbird.nix
    ./keepassxc.nix
    ./element.nix
    ./freetube.nix
    ./rbw.nix
    # ./distrobox.nix
  ];
}
