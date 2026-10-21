{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.wireless-audit;
in
{
  options.modules.wireless-audit = {
    enable = lib.mkEnableOption ''
      WiFi monitor-mode auditing toolbox: aircrack-ng (airmon-ng, airodump-ng,
      aireplay-ng, aircrack-ng), wifite2, airgeddon and the supporting
      utilities, plus a helper that flips the USB RTL8812AU adapter between
      NetworkManager client mode and monitor mode.
    '';

    # Kernel used by the audit specialisation below. It has to be a kernel
    # the out-of-tree driver still builds against:
    #   * Linux <= 6.12: upstream driver builds unmodified (the kernel still
    #     wires EXTRA_CFLAGS into ccflags-y, and the cfg80211 ops still take
    #     "struct net_device *").
    #   * Linux 6.13+: cfg80211 moved to "struct wireless_dev *" and the
    #     driver does not implement that yet.
    #   * Linux 6.15+: the kernel dropped "ccflags-y += $(EXTRA_CFLAGS)", so
    #     the driver needs the patches in pkgs/rtl88xxau-aircrack.nix.
    # nixpkgs' 6.12 is the newest non-EOL LTS that satisfies both.
    auditKernelPackages = lib.mkOption {
      # A kernel package SET (pkgs.linuxPackages_6_12), not a single package.
      type = lib.types.attrs;
      default = pkgs.linuxPackages_6_12;
      defaultText = lib.literalExpression "pkgs.linuxPackages_6_12";
      description = ''
        Kernel package set the WiFi audit specialisation boots with. It must
        be a kernel the out-of-tree RTL8812AU driver can be built for.
      '';
    };

    # Build the audit specialisation at all. It boots a different kernel than
    # the normal system, so it is a deliberate, separate boot entry.
    auditSpecialisation = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Build the "wireless-audit" specialisation: a boot entry that runs the
        audit toolkit on a kernel that can load the out-of-tree RTL8812AU
        driver (monitor mode + packet injection). The default boot is
        untouched.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # The audit toolkit. Everything here needs raw socket access and
    # CAP_NET_ADMIN, so it is meant to be run as root (sudo) - see the
    # `wifi-monitor` helper below, which handles the part that has to
    # happen before the tools start (NetworkManager must not manage the
    # adapter while it is in monitor mode).
    environment.systemPackages =
      (with pkgs; [
        # --- core suite ---
        aircrack-ng # airmon-ng, airodump-ng, aireplay-ng, aircrack-ng
        wifite2 # the main "point and click" auditor
        (airgeddon.override {
          supportHashCracking = true; # hcxdumptool/hcxtools/hashcat/john
          supportEvilTwin = true; # bettercap/dnsmasq/ettercap/hostapd
          supportX11 = true; # xterm-based UI
        })

        # --- 802.11 attack / analysis helpers ---
        hcxdumptool # PMKID capture (needs monitor mode + TX)
        hcxtools # hcxpcapng/pmkid conversions
        reaverwps-t6x # WPS brute force
        bully # WPS brute force (alternative)
        pixiewps # offline WPS PIN bruteforce
        mdk4 # packet injection / DoS
        bettercap # MITM / recon suite
        kismet # passive sniffer / IDS
        cowpatty # offline WPA dictionary attack
        macchanger # MAC spoofing
        hashcat # offline cracking
        john # offline cracking
        crunch # wordlist generator

        # --- runtime dependencies the tools shell out to ---
        iw # nl80211 control
        iproute2 # ip
        ethtool # link detection
        util-linux # provides the rfkill binary
        wireless-regdb # CRDA regulatory database
        wireshark-cli # tshark
        usbutils
        pciutils
      ])
      ++ [
        # -------------------------------------------------------------------
        # Monitor-mode helper.
        #
        # WHY THIS EXISTS: the box has TWO radios and NetworkManager drives
        # both from a single shared wpa_supplicant instance.
        # `airmon-ng check kill` (which wifite2/airgeddon like to run) kills
        # wpa_supplicant - and with it the INTERNAL Intel radio's connection
        # too, not just the USB stick. So the adapter is flipped to monitor
        # mode deterministically instead: NetworkManager is told to stop
        # managing that one device, the device is switched to monitor type,
        # and the tools then find a ready-made monitor interface and use it
        # as-is.
        #
        # The helper deliberately matches the USB adapter by USB id
        # (0bda:8812) and never touches the internal radio.
        # -------------------------------------------------------------------
        (pkgs.writeShellScriptBin "wifi-monitor" ''
          #!/usr/bin/env bash
          set -euo pipefail

          USB_VENDOR="0bda"
          USB_MODEL="8812"
          # Drivers that can own this stick. 88XXau is the out-of-tree
          # aircrack-ng driver (monitor mode + injection); rtw88_8812au
          # is the in-kernel driver (client mode only).
          MONITOR_DRIVERS=("88XXau" "88XXau_" "rtw88_8812au")

          die() { echo "wifi-monitor: $*" >&2; exit 1; }

          need_root() {
            if [ "$(id -u)" -ne 0 ]; then
              die "must run as root (try: sudo wifi-monitor $*)"
            fi
          }

          iface_driver() {
            local dev="$1" link
            link="$(readlink -f "/sys/class/net/$dev/device/driver" 2>/dev/null || true)"
            if [ -n "$link" ]; then basename "$link"; else echo ""; fi
          }

          iface_usb_ids() {
            local dev="$1" path
            path="$(readlink -f "/sys/class/net/$dev/device" 2>/dev/null || true)"
            [ -n "$path" ] || return 0
            udevadm info -q property -p "$path" 2>/dev/null \
              | sed -n 's/^ID_VENDOR_ID=//p; s/^ID_MODEL_ID=//p' \
              | tr '\n' ' '
          }

          is_audit_iface() {
            local dev="$1" ids driver d
            ids="$(iface_usb_ids "$dev")"
            case "$ids" in
              *"$USB_VENDOR $USB_MODEL"*) return 0 ;;
            esac
            driver="$(iface_driver "$dev")"
            for d in "''${MONITOR_DRIVERS[@]}"; do
              [ "$driver" = "$d" ] && return 0
            done
            return 1
          }

          list_ifaces() {
            local path dev
            for path in /sys/class/net/*; do
              dev="$(basename "$path")"
              [ "$dev" = "lo" ] && continue
              is_audit_iface "$dev" && echo "$dev"
            done
          }

          detect() {
            if [ -n "''${1:-}" ]; then
              [ -d "/sys/class/net/$1" ] || die "no such interface: $1"
              echo "$1"
              return 0
            fi
            local found
            found="$(list_ifaces)"
            [ -n "$found" ] || die "no audit adapter found (plug in the USB RTL8812AU stick)"
            if [ "$(printf '%s\n' "$found" | wc -l)" -gt 1 ]; then
              die "several audit adapters found:
          $found
          pass the interface explicitly"
            fi
            echo "$found"
          }

          mode_of() {
            iw dev "$1" info 2>/dev/null \
              | sed -n 's/^[[:space:]]*type \(.*\)$/\1/p' | head -1
          }

          cmd_status() {
            local dev driver ids
            for dev in $(list_ifaces); do
              driver="$(iface_driver "$dev")"
              ids="$(iface_usb_ids "$dev")"
              echo "interface : $dev"
              echo "  driver  : $driver"
              echo "  usb ids : $ids"
              echo "  mode    : $(mode_of "$dev" || echo unknown)"
              echo "  nm      : $(nmcli -t -f DEVICE,STATE device show "$dev" 2>/dev/null | head -1 || echo unmanaged)"
              echo
            done
            echo "other radios (never touched by this helper):"
            for dev in /sys/class/net/*; do
              dev="$(basename "$dev")"
              [ "$dev" = "lo" ] && continue
              is_audit_iface "$dev" || echo "  $dev ($(iface_driver "$dev"))"
            done
          }

          cmd_up() {
            need_root up
            local dev
            dev="$(detect "''${1:-}")"
            # 1. keep NetworkManager away from this device
            nmcli device set "$dev" managed no 2>/dev/null || true
            # 2. the radio must be unblocked
            rfkill unblock wifi 2>/dev/null || true
            # 3. down, switch type, up
            ip link set "$dev" down
            if ! iw dev "$dev" set type monitor; then
              echo "wifi-monitor: $dev does not support monitor mode." >&2
              echo "  The in-kernel rtw88_8812au driver cannot do monitor mode" >&2
              echo "  (it advertises only STATION|AP|ADHOC); the out-of-tree" >&2
              echo "  88XXau driver can." >&2
              nmcli device set "$dev" managed yes 2>/dev/null || true
              ip link set "$dev" up
              exit 1
            fi
            ip link set "$dev" up
            echo "interface : $dev"
            echo "  mode    : $(mode_of "$dev")"
            echo
            echo "Now run the tools against it, e.g.:"
            echo "  sudo wifite -i $dev"
            echo "  sudo airgeddon      # pick $dev when asked"
            echo "  sudo airodump-ng -i $dev"
            echo
            echo "Undo with: sudo wifi-monitor down $dev"
          }

          cmd_down() {
            need_root down
            local dev
            dev="$(detect "''${1:-}")"
            ip link set "$dev" down
            iw dev "$dev" set type managed 2>/dev/null || true
            ip link set "$dev" up
            nmcli device set "$dev" managed yes 2>/dev/null || true
            echo "interface : $dev back to managed (NetworkManager) mode"
          }

          case "''${1:-}" in
            up)
              shift
              cmd_up "''${1:-}"
              ;;
            down)
              shift
              cmd_down "''${1:-}"
              ;;
            status) cmd_status ;;
            "" | -h | --help | help)
              printf '%s\n' \
                'wifi-monitor - flip the USB RTL8812AU adapter between' \
                'NetworkManager client mode and monitor mode.' \
                "" \
                'COMMANDS' \
                '  sudo wifi-monitor up [iface]     # -> monitor mode' \
                '  sudo wifi-monitor down [iface]   # -> managed client mode' \
                '  wifi-monitor status              # show adapters and modes' \
                "" \
                'The internal Intel radio is never touched. Note that' \
                '`airmon-ng check kill` is deliberately NOT used here: it' \
                'would kill the shared wpa_supplicant and take the internal' \
                'radio connection down with it.'
              ;;
            *) die "unknown command: $1 (try: wifi-monitor --help)" ;;
          esac
        '')
      ];

    # -----------------------------------------------------------------------
    # The audit environment.
    #
    # The in-kernel rtw88_8812au driver CANNOT do monitor mode: the 7.2
    # kernel source shows its wiphy advertises only
    #   BIT(NL80211_IFTYPE_STATION) | BIT(NL80211_IFTYPE_AP) | BIT(NL80211_IFTYPE_ADHOC)
    # (drivers/net/wireless/realtek/rtw88/main.c), so airmon-ng/wifite/
    # airgeddon have nothing to work with. The out-of-tree aircrack-ng
    # 88XXau driver does support monitor mode AND packet injection
    # (CONFIG_WIFI_MONITOR=y), but it only builds against kernels up to
    # 6.12 (see the option docs above).
    #
    # Rather than moving the whole laptop off the cachy kernel, this is a
    # NixOS SPECIALISATION: a separate boot entry that runs the audit
    # environment on the 6.12 LTS kernel with the out-of-tree driver
    # loaded. The normal boot keeps the cachy kernel and the in-kernel
    # rtw88 driver for ordinary client-mode use.
    #
    # Boot it from the bootloader (systemd-boot), or:
    #   sudo /run/current-system/specialisation/wireless-audit/bin/switch-to-configuration test
    # -----------------------------------------------------------------------
    specialisation.wireless-audit = lib.mkIf cfg.auditSpecialisation {
      inheritParentConfig = true;
      configuration = {
        # mkForce: the parent config already defines boot.kernelPackages
        # (the cachy kernel) and the specialisation inherits the parent
        # config, so this has to win explicitly.
        boot.kernelPackages = lib.mkForce cfg.auditKernelPackages;

        # The out-of-tree module, built for THIS kernel.
        boot.extraModulePackages = [
          (cfg.auditKernelPackages.callPackage ../../pkgs/rtl88xxau-aircrack.nix { })
        ];

        # NOTE: the module is NOT in the initrd, and cannot be. The systemd
        # initrd in current nixpkgs carries no kernel modules at all (no
        # modules.alias either), and boot.initrd.availableKernelModules is
        # not consumed by it - it only exists for the old initrd builder.
        # It does not matter here: the module lives in the kernel's module
        # tree (boot.extraModulePackages), whose modules.alias maps
        # usb:v0BDAp8812d* -> 88XXau, so udev loads it as soon as the stick
        # is plugged in. If the stick is already plugged at boot, it stays
        # unbound until switch-root (rtw88_8812au is blacklisted, and the
        # initrd has no driver for it) and binds right after the real
        # udev's coldplug replay - a moment later, not a problem.

        # rtw88_8812au and 88XXau both claim 0bda:8812; the in-kernel one
        # must not win. mkForce because boot.kernelModules is a list and
        # would otherwise be concatenated with the parent's value.
        boot.kernelModules = lib.mkForce (lib.filter (m: m != "rtw88_8812au") config.boot.kernelModules);
        boot.blacklistedKernelModules = [ "rtw88_8812au" ];
      };
    };
  };
}
