{ pkgs, ... }:
{
  imports = [
    ./easyeffects.nix
    ./extensions.nix
    ./firefox.nix
    # ./vscode.nix
    ./ghostty.nix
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
