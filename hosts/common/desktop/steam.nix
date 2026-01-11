{ pkgs, lib, ... }:
{
  environment.systemPackages = [
    pkgs.wineWowPackages.stable
    pkgs.wine
    (pkgs.wine.override { wineBuild = "wine64"; })
    pkgs.wineWowPackages.staging
    pkgs.winetricks
    pkgs.wineWowPackages.waylandFull
  ];

  programs.steam = {
    enable = true;
    #  remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
    #  dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
  };
  hardware.graphics.enable32Bit = true; # Enables support for 32bit libs that steam uses

  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "steam"
      "steam-original"
      "steam-run"
    ];
}
