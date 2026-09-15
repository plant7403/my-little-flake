# Placeholder for Todo 5 (desktop QA). Fleshed out there; keep minimal here.
{ lib, ... }:
{
  imports = [ ./common.nix ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "vm-desktop";
}
