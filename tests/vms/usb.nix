# vm-usb — Realtek RTL8812AU (0bda:8812) USB-wifi ISOLATION BENCH.
#
# Purpose: plugging the stick into stellar drops host networking for ~15-60s
# (forensics 2026-09-23 09:09/09:10: stick flaps USB2 bus 3-4 -> USB3 bus 4-5
# with a USBGuard block/allow/authorize dance, a new wlan0->wlp0s20f0u5
# appears, wpa_supplicant.service restarts, NM logs "Couldn't initialize
# supplicant interface: Name owner lost" for the INTERNAL wlp0s20f3, which
# re-authenticates to Eventos ~15s later). The USB "Eventos" profile is
# autoconnect:no so NM is not stealing the connection — the outage is the
# supplicant restart + interface churn, not a route steal. This VM has NO
# USBGuard, NO second wifi interface, NO host TLP — if the stick is stable
# here, the driver is fine and the host integration is the culprit.
#
# Device: Realtek RTL8812AU USB wifi stick (lsusb 0bda:8812, "802.11n NIC",
# serial 123456; driver rtw88_8812au in-kernel). Vendor/product match so
# replugs reattach (hash/port pinning breaks — same stick re-enumerates).
#
# SAFE REPRO (host loses internal wifi ~15-60s at plug time — be on local
# terminal, not SSH-over-wifi):
#   1. Confirm host primary is internal: `nmcli device` (wlp0s20f3 connected).
#   2. Plug the stick, wait 60s, confirm internal re-connected to Eventos.
#   3. Reboot THIS vm (QEMU grabs USB at startup only): kill old QEMU pid,
#      relaunch the run-vm command below, SSH :2225, run guest checks.
#   4. Unplug when done; host internal flaps once more and recovers.
#
# Launch (repo root, out-link outside the tree so `result` never dirties it):
#   mkdir -p /tmp/vm-usb && nix build .#vm-usb-vm --out-link /tmp/vm-usb/run-vm
#   cd /tmp/vm-usb && bash run-vm/bin/run-vm-usb-vm \
#     -netdev user,id=user.1,net=10.0.6.0/24,hostfwd=tcp::2225-:22 \
#     -device virtio-net-pci,netdev=user.1
# Then: ssh -p 2225 inti@localhost (password `vm-test`).
# Guest checks: `lsusb -d 0bda:8812`, `nmcli device`, `iw dev`.
#
# Host notes:
# - QEMU runs as the invoking user and needs rw on /dev/bus/usb/<bus>/<dev>.
#   If permission is denied, check udev/plugdev.
# - Plug the stick in BEFORE starting the VM (vendor/product match happens
#   at QEMU startup; hot-plug after boot needs virsh attach-device instead).
# - The stick is currently UNPLUGGED (lsusb 2026-09-23 shows no 0bda:8812).
{ lib, pkgs, ... }:
let
  # Realtek RTL8812AU — QEMU wants hex with 0x prefix (lsusb shows bare hex).
  usbVendorId = "0x0bda";
  usbProductId = "0x8812";
in
{
  imports = [ ./common.nix ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "vm-usb";

  # Small (2G/2c/20G) — host runs hot. NOTE: vmVariant is a full machine
  # submodule (not flat keys), so VM resources nest under `virtualisation`
  # (see tty.nix). qemu.options appends raw QEMU argv to the run-vm script.
  virtualisation.vmVariant = lib.mkForce {
    virtualisation = {
      memorySize = 2048;
      cores = 2;
      diskSize = 20480;
      graphics = false;
      qemu.options = [
        "-device"
        "qemu-xhci"
        "-device"
        "usb-host,vendorid=${usbVendorId},productid=${usbProductId}"
      ];
    };
  };

  # Serial console: serial-getty@ttyS0 spawns from this cmdline.
  boot.kernelParams = [ "console=ttyS0,115200n8" ];

  # In-kernel driver, same as the stellar host (no out-of-tree package:
  # rtl8812au is broken on kernel >= 6.15). usbmon enables USB-level tracing
  # (cat /sys/kernel/debug/usb/usbmon/0u) when driver-vs-bus is in question.
  boot.kernelModules = [
    "rtw88_8812au"
    "usbmon"
  ];

  # Client mode via NetworkManager (mirrors the host). Wired virtio-net
  # stays as the management path (SSH on 2225); wifi is the test path.
  # DEBUG log level is GUEST-ONLY verbosity for the bench (host untouched).
  networking.networkmanager.enable = lib.mkForce true;
  networking.networkmanager.logLevel = lib.mkForce "DEBUG";

  # rtw88 lacks MAC-spoof support — scan with the real address
  # (mirrors modules/nixos/system/system.nix:229).
  environment.etc."NetworkManager/conf.d/20-rtw88-no-mac-randomize.conf".text = ''
    [device-rtw88-usb]
    match-device=driver:rtw88_8812au
    wifi.scan-rand-mac-address=no
  '';

  # USB device visibility + never autosuspend the wifi stick in the guest
  # (mirrors modules/nixos/system/hardware.nix:195 + power.nix denylist).
  services.udev.extraRules = ''
    SUBSYSTEM=="usb", MODE="0666"
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0bda", ATTR{idProduct}=="8812", ATTR{power/autosuspend}="-1", ATTR{power/control}="on"
  '';

  environment.systemPackages = with pkgs; [
    usbutils # lsusb check
    iw # iw dev/link/scan check
    networkmanager # nmcli device/wifi/radio check (covers rfkill state)
    ethtool # link/no-carrier diagnosis
    tcpdump # capture DHCP/EAPOL when associating (owner runs with sudo)
    wpa_supplicant # wpa_cli status for supplicant-level debugging
  ];

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = lib.mkDefault true;
  };
}
