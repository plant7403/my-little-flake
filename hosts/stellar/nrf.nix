{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    nrfutil
    nrf5-sdk
    nrfconnect
    nrf-command-line-tools
    nrfconnect-bluetooth-low-energy
    nrf-udev
  ];
}
