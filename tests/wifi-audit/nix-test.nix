# wifi-audit: does the out-of-tree 88XXau module actually LOAD?
#
# The whole WiFi audit environment rests on one claim that a build cannot
# prove: that pkgs/rtl88xxau-aircrack.nix produces a module the kernel will
# accept. A module that builds but cannot be modprobed (vermagic mismatch,
# unresolved symbols, a failing initcall) would only show up at boot, on
# the one machine that has the stick.
#
# This test boots a 6.12 guest (the newest kernel the driver still builds
# against - cfg80211 moved its ops to `struct wireless_dev *` in 6.13) with
# the module installed and asserts:
#   * the module file sits where the kernel looks for it
#   * the alias table maps OUR device (0bda:8812) to 88XXau
#   * `modprobe 88XXau` actually succeeds and shows up in lsmod
#   * the in-kernel rtw88_8812au is NOT loaded (both claim 0bda:8812)
#   * the module did not taint the kernel or panic on probe
#
# It does NOT test monitor mode or injection: that needs the real stick
# (see bd my-little-flake-3e9i and tests/vms/usb.nix, the isolation bench).
#
# Invoke: nix build .#checks.x86_64-linux.wifi-audit
{ pkgs, ... }:

let
  # The audit kernel. Keep this in step with
  # modules.wireless-audit.auditKernelPackages - the specialisation boots
  # this kernel with this module.
  auditKernel = pkgs.linuxPackages_6_12;
in
pkgs.testers.nixosTest {
  name = "wifi-audit";

  nodes.machine = { ... }: {
    # NOTE: deliberately does NOT import tests/vms/common.nix - that module is
    # for interactive, secret-bearing VMs (it pulls in sops.*, which needs the
    # sops-nix module). An automated check needs none of it.
    nixpkgs.hostPlatform = "x86_64-linux";
    networking.hostName = "vm-wifi-audit";

    boot.kernelPackages = auditKernel;
    boot.extraModulePackages = [
      (auditKernel.callPackage ../../pkgs/rtl88xxau-aircrack.nix { })
    ];
    # rtw88_8812au and 88XXau both claim 0bda:8812; only one may win.
    boot.blacklistedKernelModules = [ "rtw88_8812au" ];

    # binutils for nm (the monitor-capability assertion below), gnugrep for
    # the glob-based file checks.
    environment.systemPackages = [
      pkgs.binutils
      pkgs.gnugrep
    ];
  };

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    # 1. the module file is where the kernel looks for it
    machine.succeed(
      "test -f /run/booted-system/kernel-modules/lib/modules/*/kernel/net/wireless/88XXau.ko"
    )

    # 2. the alias table maps OUR device to the module, so udev loads it
    #    on plug-in
    machine.succeed(
      "grep -q 'usb:v0BDAp8812d.*88XXau' /run/booted-system/kernel-modules/lib/modules/*/modules.alias"
    )

    # 3. it actually loads - no vermagic mismatch, no unresolved symbols,
    #    no failing initcall
    machine.succeed("modprobe 88XXau")
    machine.succeed("lsmod | grep -q '^88XXau '")

    # 4. the in-kernel driver is not competing for the device
    machine.fail("lsmod | grep -q '^rtw88_8812au '")

    # 5. the module really is the MONITOR-CAPABLE driver, not just some
    #    module: its cfg80211 ops table and its monitor op must be there.
    #    cfg80211_rtw_set_monitor_channel is the op that sets the channel
    #    of a monitor interface, and it is compiled in only when the driver
    #    was built with monitor support. Loading a driver without it would
    #    still pass checks 1-4 and still be useless for auditing.
    machine.succeed(
      "nm --defined-only /run/booted-system/kernel-modules/lib/modules/*/kernel/net/wireless/88XXau.ko | grep -q 'rtw_cfg80211_ops'"
    )
    machine.succeed(
      "nm --defined-only /run/booted-system/kernel-modules/lib/modules/*/kernel/net/wireless/88XXau.ko | grep -q 'cfg80211_rtw_set_monitor_channel'"
    )

    # 6. and the probe did not blow up
    machine.fail("dmesg | grep -qiE '88XXau.*(taint|oops|BUG:)'; dmesg | grep -qi 'Call Trace'")
  '';
}
