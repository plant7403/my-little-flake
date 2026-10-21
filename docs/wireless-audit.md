# WiFi audit environment (monitor mode + injection on stellar)

How to actually use the USB RTL8812AU stick (0bda:8812) for WiFi auditing on
`stellar`, why the setup is shaped the way it is, and what is still unproven.

Authoritative sources: `modules/nixos/wireless-audit.nix` (the module),
`pkgs/rtl88xxau-aircrack.nix` (the driver), `tests/wifi-audit/nix-test.nix`
(the check), bd `my-little-flake-3e9i` (the remaining runtime checklist).

---

## 1. The constraint that shapes everything

The stick is a Realtek RTL8812AU. Its **in-kernel** driver (`rtw88_8812au`)
cannot do monitor mode — the 7.2 kernel source shows its wiphy advertising
only `STATION | AP | ADHOC` (`drivers/net/wireless/realtek/rtw88/main.c:2286`).
No `MONITOR` bit, no injection. So `airmon-ng`, `wifite` and `airgeddon` had
nothing to work with, no matter how they were configured.

The **out-of-tree** aircrack-ng `88XXau` driver does both (its
`CONFIG_WIFI_MONITOR=y`), but it only builds against kernels up to 6.12:

| kernel | why it fails |
|---|---|
| ≤ 6.14 | works upstream, unpatched |
| 6.15+ | kernel dropped `ccflags-y += $(EXTRA_CFLAGS)` → the driver loses every `-D`/`-I`; also timer API rename, `strncpy()` removed, PPPoE tag structs hidden from `__KERNEL__` |
| 6.13+ | cfg80211 moved its ops to `struct wireless_dev *`; upstream never implemented that |
| GCC ≥ 14 | `-Wincompatible-pointer-types` became an error |

`pkgs/rtl88xxau-aircrack.nix` patches the 6.15+ breakage, so **6.12 LTS is
the newest kernel the driver supports** (6.18 is too new; 6.13–6.17 and 6.19
are EOL-removed from nixpkgs).

---

## 2. Two kernels, one box

| | normal boot | `wireless-audit` specialisation |
|---|---|---|
| kernel | cachy 7.2.8-lto | nixpkgs 6.12 LTS |
| USB stick driver | `rtw88_8812au` (client mode only) | `88XXau` (monitor + injection) |
| audit tools | present (inert) | present |
| how to get there | — | systemd-boot entry, or activate + reboot |

The specialisation inherits the parent config (`inheritParentConfig = true`)
and overrides the kernel, adds the module via `boot.extraModulePackages`,
drops `rtw88_8812au` from `boot.kernelModules` (`mkForce` — it is a list, so
the parent's value would otherwise be *concatenated*) and blacklists it (both
drivers claim 0bda:8812). The parent's `specialisation/` directory is what
the init script walks to create the boot entry.

The tools live in the **normal** system too — they are inert until someone
runs them as root, so there is no reason to boot the specialisation just to
have `wifite` on `PATH`.

---

## 3. The workflow

```bash
# 1. rebuild + activate the parent (creates the boot entry)
systemctl start nixos-rebuild-agent

# 2. reboot into the "wireless-audit" entry in systemd-boot
#    (the 6.12 kernel only takes effect after a reboot)

# 3. find the adapter — the out-of-tree driver does NOT name it wlp0s20f0u5
iw dev                       # or: ip -brief link
lsmod | grep 88XXau          # must be loaded

# 4. flip it to monitor mode
sudo wifi-monitor status
sudo wifi-monitor up <iface>
iw dev <iface> info          # must say "type monitor"

# 5. prove injection works (this is what rtw88 could never do)
sudo aireplay-ng --test <iface>    # MUST report injection OK

# 6. audit
sudo wifite -i <iface>
sudo airgeddon                 # pick the interface when asked

# 7. back to client mode
sudo wifi-monitor down <iface>
```

### Use `wifi-monitor`, not `airmon-ng check kill`

`airmon-ng check kill` kills `wpa_supplicant`. On this box NetworkManager
drives **both** radios from one shared supplicant instance, so that would take
the **internal Intel radio's connection down too** — not just the USB stick.
`wifi-monitor` instead unmanages only the USB device in NetworkManager and
switches its type, leaving the internal radio alone. The tools then find a
ready-made monitor interface and use it as-is.

The helper matches the adapter by USB id (`0bda:8812`) and by driver name, so
it never touches `wlp0s20f3` (iwlwifi).

### What to expect

- **The interface is renamed.** The out-of-tree driver does not use the
  in-kernel name. Find it with `iw dev`.
- **The "Eventos" NM profile will not match** inside the specialisation — it
  is bound to the old interface name/MAC. Recreate it if you want the USB
  stick to be a working failover there.
- **If the stick is already plugged at boot**, it stays unbound until
  switch-root (the initrd has no driver for it and `rtw88_8812au` is
  blacklisted), then binds on udev's coldplug replay. A moment later, not a
  problem.

---

## 4. What is proven, and what is not

**Proven (no hardware needed):**

- Both systems build: parent (cachy 7.2.8) and specialisation (6.12.110),
  with `88XXau.ko` in the module tree (`vermagic 6.12.110`,
  `alias usb:v0BDAp8812d* → 88XXau`).
- `nix build .#checks.x86_64-linux.wifi-audit` → exit 0. A 6.12 guest
  installs the module and asserts: the `.ko` is where the kernel looks for
  it, `modules.alias` maps our device to it, **`modprobe 88XXau` succeeds**,
  `rtw88_8812au` is *not* loaded, and the probe neither tainted the kernel
  nor panicked. This is the check that closes "it builds, but will the kernel
  accept it".
- `wifi-monitor` was extracted from the built derivation and **run**: syntax
  OK, `--help` prints, `status` lists the internal radio under "other radios"
  and does not treat it as an audit adapter, `up` refuses without root.

**Not proven — needs the physical stick** (bd `my-little-flake-3e9i`):

- that `88XXau` binds the real device and enumerates,
- that `iw dev <iface> set type monitor` succeeds on it,
- that injection works (`aireplay-ng --test`),
- that the internal radio stays up inside the specialisation.

`tests/vms/usb.nix` is the existing isolation bench for this exact stick and
documents the safe launch procedure (plug the stick in *before* starting the
VM, SSH `:2225`, password `vm-test`).

**Fallback:** if the audit driver misbehaves at runtime, a MediaTek
MT7612U/MT7921AU adapter would give monitor + injection on the cachy 7.2.8
kernel through in-kernel `mt76`, with zero driver work.

---

## 5. Traps worth remembering

- **A build is not a load.** A kernel module can compile perfectly and still
  be rejected by the kernel (vermagic, symbols, initcall). That is why
  `tests/wifi-audit/nix-test.nix` exists instead of just building the `.ko`.
- **The systemd initrd in current nixpkgs carries no kernel modules at all**
  and has no `modules.alias`; `boot.initrd.availableKernelModules` is not
  consumed by it (it only ever existed for the old initrd builder). The
  module therefore reaches the system through `boot.extraModulePackages` and
  udev, not through the initrd.
- **Heredocs inside Nix `''` strings are a trap twice over:** the terminator
  must sit at column 0 of the *generated* script, and any line in the text
  equal to the terminator ends the heredoc early. Prefer
  `printf '%s\n' 'line' …` in generated scripts.
