{ pkgs, lib, ... }:
{
  environment.systemPackages = [
    pkgs.wineWow64Packages.stable
    pkgs.wine
    (pkgs.wine.override { wineBuild = "wine64"; })
    pkgs.wineWow64Packages.staging
    pkgs.winetricks
    pkgs.wineWow64Packages.waylandFull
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
