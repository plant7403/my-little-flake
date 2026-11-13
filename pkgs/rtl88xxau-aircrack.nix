# Out-of-tree Realtek RTL8812AU/8811AU/8821AU/8814AU driver (aircrack-ng fork).
#
# WHY THIS EXISTS INSTEAD OF nixpkgs' `rtl88xxau-aircrack`:
# nixpkgs pins the 2024-04-09 upstream revision and marks the package
# `broken = kernel.kernelAtLeast "6.17"`. That is accurate, but the reason was
# never documented, and the real breakage is both older and much simpler:
#
#   * Up to Linux v6.14, scripts/Makefile.lib contained
#         ccflags-y += $(EXTRA_CFLAGS)
#     This driver passes EVERY compile-time knob (all of its -D config macros
#     and all of its -I include paths) through EXTRA_CFLAGS. Linux v6.15
#     dropped that line, so from v6.15 on every one of those flags is silently
#     discarded and the build dies on a missing <drv_types.h>.
#   * Linux v6.15 also reworked the timer API: from_timer() and
#     del_timer_sync() were removed (replaced by timer_container_of() and
#     timer_delete_sync()), and <linux/timer.h> stopped being reachable
#     transitively. The driver never included it itself.
#   * Linux v6.15 removed strncpy() from the kernel entirely (declaration AND
#     implementation); strcpy()/strcat() survived, only their declarations
#     moved. The driver still calls strncpy() in ~15 places.
#   * The in-kernel PPPoE tag members (struct pppoe_hdr::tag and
#     struct pppoe_tag::tag_data) are now only defined for userspace builds
#     of <uapi/linux/if_pppox.h>; an in-kernel consumer sees neither.
#
# All of the above are patched here, which is why this package builds on
# 6.15 and newer. The upstream revision used is the newest one (2026-03-17,
# "fix build for kernel 6.19"). It carries CONFIG_WIFI_MONITOR=y, i.e.
# monitor mode AND packet injection - the two things the in-kernel rtw88
# driver cannot do (rtw88 advertises only STATION|AP|ADHOC; see the 7.2.6
# kernel source, drivers/net/wireless/realtek/rtw88/main.c:2286).
#
# SUPPORTED KERNEL RANGE: up to v6.19. Linux v7.0 switched the cfg80211 ops
# to "struct wireless_dev *", which upstream has not implemented yet; the
# build then fails in os_dep/linux/ioctl_cfg80211.c with incompatible
# pointer types. Porting that is a separate, much larger job.
#
# Usage (from a NixOS config, against the running kernel):
#   boot.extraModulePackages = [
#     (config.boot.kernelPackages.callPackage ./pkgs/rtl88xxau-aircrack.nix { })
#   ];
{
  lib,
  stdenv,
  fetchFromGitHub,
  kernel,
}:

let
  # Linux v6.15 is where the kernel dropped "ccflags-y += $(EXTRA_CFLAGS)"
  # from scripts/Makefile.lib and reworked the timer API. Below that the
  # upstream driver builds unmodified; from v6.15 on it needs the patches.
  kernelAtLeast615 = lib.versionAtLeast kernel.version "6.15";

  # Re-add the kernel wiring that v6.15 removed. The absolute include paths
  # are needed because for external modules kbuild's $(src) expands to
  # $(srcroot)/$(obj) (= <module dir>/<module dir>), not the module dir.
  ccflagsPatch = ''
    awk '
      !done && index($0, "ifneq ($(KERNELRELEASE),)") == 1 {
        print
        print "ccflags-y += $(EXTRA_CFLAGS)"
        print "ccflags-y += -I$(CURDIR)/include -I$(CURDIR)/hal/phydm -I$(CURDIR)/platform -I$(CURDIR)/hal/btc -I$(CURDIR)/os_dep/linux"
        done=1
        next
      }
      { print }
    ' ./Makefile > ./Makefile.new
    mv ./Makefile.new ./Makefile
  '';

  timerPatch = ''
        substituteInPlace ./include/osdep_service_linux.h \
          --replace-fail '#include <linux/module.h>' '#include <linux/module.h>
    #include <linux/timer.h>' \
          --replace-fail 'from_timer(ptimer, in_timer, timer)' 'timer_container_of(ptimer, in_timer, timer)' \
          --replace-fail 'del_timer_sync(&ptimer->timer)' 'timer_delete_sync(&ptimer->timer)'
  '';

  # Linux v6.15 removed strncpy() from the kernel entirely. The driver still
  # calls it in ~15 places, so provide an exact-semantics replacement: copy
  # at most count bytes and zero-fill the remainder, like the real strncpy().
  # <linux/string.h> is included explicitly because the kernel no longer
  # pulls it in implicitly. The in-C version guard keeps this harmless on
  # older kernels.
  strncpyPatch = ''
        substituteInPlace ./include/osdep_service_linux.h \
          --replace-fail '#include <linux/version.h>' '#include <linux/version.h>
    #include <linux/string.h>
    #if LINUX_VERSION_CODE >= KERNEL_VERSION(6, 15, 0)
    static inline size_t rtw_strncpy(char *dest, const char *src, size_t count)
    {
    size_t len = strnlen(src, count);

    if (len < count)
    memset(dest + len, 0, count - len);
    memcpy(dest, src, len);
    return len;
    }
    #define strncpy(dest, src, count) rtw_strncpy((dest), (src), (count))
    #endif'
  '';

  # The 6.12.y stable branch received the 3-argument set_monitor_channel
  # API (wiphy, netdev, chandef) as a backport, but the driver picks its
  # signature from LINUX_VERSION_CODE >= 6.13 - so on 6.12.111 it registers
  # the 2-argument form and the kernel would call it with the netdev in the
  # chandef slot. The kernel's own header is the only reliable oracle, so
  # read it and pin the driver's signature to what the kernel actually
  # expects. Without this the mismatch is a WARNING that GCC >= 14 turns
  # into an error, and silencing that warning would ship a broken op.
  monitorChanPatch = ''
    KCFG="${kernel.dev}/lib/modules/${kernel.modDirVersion}/source/include/net/cfg80211.h"
    if grep -A2 'set_monitor_channel)(struct wiphy' "$KCFG" 2>/dev/null \
      | grep -q 'struct net_device \*dev'; then
      substituteInPlace ./os_dep/linux/ioctl_cfg80211.c \
        --replace-fail '#if (LINUX_VERSION_CODE >= KERNEL_VERSION(6, 13, 0))' \
          '#if 1 /* kernel uses the 3-arg set_monitor_channel API (backported into 6.12.y) */'
    fi
  '';

  # The PPPoE tag members are only defined for userspace builds of
  # <uapi/linux/if_pppox.h> now, so an in-kernel consumer sees a
  # struct pppoe_hdr without ::tag and a struct pppoe_tag without
  # ::tag_data. Mirror the old (pre-6.x) in-kernel layout locally so the
  # driver's PPPoE relay code keeps its original semantics. This one is
  # version-independent: the local types always shadow the kernel's.
  pppoePatch = ''
    awk '
      !done && index($0, "#include <linux/if_pppox.h>") > 0 {
        print
        print ""
        print "/* Local mirror of the pre-6.x in-kernel PPPoE layout. */"
        print "struct rtw_pppoe_tag {"
        print "\t__be16 tag_type;"
        print "\t__be16 tag_len;"
        print "\tchar tag_data[];"
        print "} __packed;"
        print ""
        print "struct rtw_pppoe_hdr {"
        print "\t__u8 type : 4;"
        print "\t__u8 ver : 4;"
        print "\t__u8 code;"
        print "\t__be16 sid;"
        print "\t__be16 length;"
        print "\tstruct rtw_pppoe_tag tag[];"
        print "} __packed;"
        done=1
        next
      }
      { print }
    ' ./core/rtw_br_ext.c > ./core/rtw_br_ext.c.new
    mv ./core/rtw_br_ext.c.new ./core/rtw_br_ext.c

    substituteInPlace ./core/rtw_br_ext.c \
      --replace-fail 'struct pppoe_hdr' 'struct rtw_pppoe_hdr' \
      --replace-fail 'struct pppoe_tag' 'struct rtw_pppoe_tag'
  '';
in
stdenv.mkDerivation {
  pname = "rtl88xxau-aircrack";
  version = "${kernel.version}-unstable-2026-03-17";

  src = fetchFromGitHub {
    owner = "aircrack-ng";
    repo = "rtl8812au";
    rev = "734485506a30d6237c2deaad666a19f8ca5379f2";
    hash = "sha256-HniQy7Ky2FdlwpSFxWKEpgYLTrSGEdMQSQdmUR+1Od8=";
  };

  nativeBuildInputs = kernel.moduleBuildDependencies;

  # Kernel modules are not position-independent executables.
  hardeningDisable = [ "pic" ];

  prePatch = ''
    substituteInPlace ./Makefile \
      --replace-fail /lib/modules/ "${kernel.dev}/lib/modules/" \
      --replace-fail /sbin/depmod \# \
      --replace-fail '$(MODDESTDIR)' "$out/lib/modules/${kernel.modDirVersion}/kernel/net/wireless/"

    ${lib.optionalString kernelAtLeast615 timerPatch}
    ${lib.optionalString kernelAtLeast615 strncpyPatch}
  '';

  postPatch = ''
    ${lib.optionalString kernelAtLeast615 ccflagsPatch}
    ${pppoePatch}
    ${monitorChanPatch}
  '';

  preInstall = ''
    mkdir -p "$out/lib/modules/${kernel.modDirVersion}/kernel/net/wireless/"
    # Dummy .cer file to satisfy module signing script that expects it.
    touch "$out/lib/modules/${kernel.modDirVersion}/kernel/net/wireless/88XXau.ko.cer"
  '';

  enableParallelBuilding = true;

  meta = {
    description = ''
      Aircrack-ng out-of-tree driver for Realtek 88XXau adapters (8811au,
      8812au, 8814au, 8821au) with monitor mode and packet injection support.
      Patched to build on Linux 6.15 - 6.19.
    '';
    homepage = "https://github.com/aircrack-ng/rtl8812au";
    license = lib.licenses.gpl2Only;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
