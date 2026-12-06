# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  pkgs,
  outputs,
  lib,
  config,
  inputs,
  ...
}:
{
  # Stylix's zed target sets font sizes unconditionally; keep the user-chosen
  # size from home-manager/zed/default.nix authoritative.
  home-manager.users.inti.programs.zed-editor.userSettings.buffer_font_size = lib.mkForce 14.0;
  home-manager.users.inti.programs.zed-editor.userSettings.ui_font_size = lib.mkForce 14.0;
  imports = [
    ./hardware-configuration.nix
    ./services
    ./sops.nix
    ./disk-config.nix
    ./clevis.nix
    ./nym.nix
    ./nym-container.nix

    ./../common/users/inti.nix
    ./../common/users/root.nix
    ./../common/virtualization.nix
    ./../common/nix_ld.nix
    inputs.pinpam.nixosModules.default

  ]
  ++ (builtins.attrValues outputs.nixosModules);

  modules.niri = {
    enable = true;
    autologin = false;
  };
  # SearXNG on 127.0.0.1:8888 (keyless engines; Brave/Exa API engines stay
  # inactive until their keys land). The former gate was a path mismatch:
  # modules.searx asked for `searx/secret_key`, but secrets/common.yaml has
  # always carried the 32-byte key as `services/searx`. The module now points
  # at that existing entry, so no sops edit is needed to enable it.
  modules.searx = {
    enable = true;
  };
  # MicroVM tooling: grain daemon (user inti) and FireCrab host API/helper.
  # Both keep their APIs on loopback; no firewall ports are opened.
  modules.grain.enable = true;
  modules.firecrab.enable = true;

  modules.stylix.enable = true;

  modules.impermanence = {
    enable = true;
    disk = "nvme";
  };

  modules.steam.enable = true;

  modules.xonsh.enable = true;

  modules.sound.enable = true;

  # Single-location power policy lives in modules/nixos/power.nix (todo 2).
  modules.power.enable = true;
  modules.ultra-tty.enable = true;
  modules.adv-tty.enable = true;
  modules.basic-gui.enable = true;
  modules.full-beautiful.enable = true;

  # Prototype (mx2a): per-session container sandbox, own WARP egress IP.
  # Remove with the module if rejected.
  modules.session-sandbox.enable = true;

  modules.passless = {
    enable = true;
    backend = "tpm";
    tpm.portable = true;
    enableAgent = true;
  };

  # Offline chat model for omp (discovered implicitly at 127.0.0.1:11434).
  # CPU-only: i7-1065G7 iGPU is not a usable compute target. Retrieval is
  # already local (pi-knowledge, multilingual-e5-small), so only generation needs this.
  # shortcut: 4B model for speed; swap for qwen2.5-coder:7b if answers are too weak.
  services.ollama = {
    enable = false;
    loadModels = [ "qwen3:4b-instruct-2507-q4_K_M" ];
    environmentVariables = {
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_MAX_LOADED_MODELS = "1";
      OLLAMA_KEEP_ALIVE = "30m";
      # plain omp sends ~16k tokens/turn; 32k + q8 KV is ~2.4GB (f16 would be ~4.7GB and got swapped).
      OLLAMA_CONTEXT_LENGTH = "32768";
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_KV_CACHE_TYPE = "q8_0";
    };
  };

  # ollama defaults to 8 threads (SMT) on this 4-core CPU: measured 0.39 tok/s decode vs 2.34 at 4.
  # No env knob exists, so bake it into a derived model; select it in omp as ollama/qwen3-4b-fast:latest.
  systemd.services.ollama-fast-model = {
    description = "Create qwen3-4b-fast (num_thread 4) ollama model";
    after = [ "ollama-model-loader.service" ];
    requires = [ "ollama-model-loader.service" ];
    wantedBy = [ "ollama.service" ];
    environment = {
      OLLAMA_HOST = "127.0.0.1:11434";
      HOME = "/tmp"; # ollama CLI panics resolving ~/.ollama without HOME
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      DynamicUser = true;
      Restart = "on-failure";
      RestartSec = "10s";
    };
    path = [ config.services.ollama.package ];
    script = ''
      printf 'FROM qwen3:4b-instruct-2507-q4_K_M\nPARAMETER num_thread 4\nPARAMETER num_ctx 32768\n' > /tmp/Modelfile
      ollama create qwen3-4b-fast -f /tmp/Modelfile
    '';
  };

  services.herdr = {
    enable = true;
    # Reopen what the previous boot was working on, as labelled tabs. Run
    # `herdr-resume --dry-run` first; it is deliberately not wired to a boot
    # timer (see modules/nixos/herdr-resume.nix).
    resume.enable = true;
    # Fancy plugin set (research 2026-09-19): Tier 0 essentials + Tier 1
    # complete. Marketplace is unreviewed upstream — trim here + rebuild to
    # drop (removal from disk is manual: `herdr plugin uninstall <name>`).
    plugins = [
      # Tier 0 — essentials (workspace, browser, editor, DAG, kanban,
      # layouts, worktrees, quota, navigator)
      "cloudmanic/herdr-plus"
      "zenbu-labs/terminal-browser/herdr-plugin"
      "zenbu-labs/terminal-code/herdr-plugin"
      "nelsonPires5/herdr-board"
      "yuk1ty/herdr-spreader"
      "devashish2203/herdr-worktrunk"
      "levi-qiao/herdr-agent-usage"
      "thanhdat77/herdr-navigator"
      # Tier 1 — productivity (viewer, review, hunks, annotate, editor, nvim,
      # vim-nav, isolated lane runner)
      "smarzban/herdr-file-viewer"
      "persiyanov/herdr-reviewr"
      "jhochenbaum/herdr-hunk-diff"
      "plannotator/herdr-annotate"
      "ChmaraX/herdr-nvim"
      "paulbkim-dev/vim-herdr-navigation"
      # Tier 1 — eye-candy + orchestration (radar, lantern, swarm DAG,
      # transcript search, workflows, auth, coordinator, titles, gh TUI)
      "hhdebb/herdr-radar"
      "aigorahub/herdr-lantern"
      "aemrebarut/herdr-dagr"
      "nicosuave/memex"
      "osolmaz/pi-workflows"
      "uwuclxdy/clauth/herdr-plugin"
      "eliasstravik/herdr-projects"
      "kryptamine/herdr-auto-title"
      "osolmaz/ghzinga/plugins/herdr"
      # Tier 1 — nix-native + remote (direnv/mise worktree setup, nixos-vm
      # pane, local+remote mirror, terminal onto another host, mobile PWA)
      "tdi/herdr-worktree-setup"
      "Slimydog21/herdr-nixos-vm"
      "nikok6/herdr-mirror"
      "AltanS/collie"
      # Parity with cluster, which has this one and stellar does not
      # (thoughts: reviews/2026-10-01-vm-proxy-cutover.md:86). Go-built via
      # `sh build.sh`, so it needs pkgs.go on the installer PATH — already
      # listed in modules/nixos/herdr.nix for herdr-auto-title.
      "Poor-Plebs/herdr-remote-panes"
      # Mobile bridge — authenticated localhost dashboard + Web Push for agent
      # status. Node plugin with no [[build]] step, so the installer script in
      # modules/nixos/herdr.nix runs `pnpm install` for it explicitly.
      # Listens on 127.0.0.1:8787 and 8787 is deliberately absent from
      # allowedTCPPorts below, so it is reachable on loopback and over
      # tailscale0 (trustedInterfaces) but NOT from the LAN. Its LAN proxy and
      # Web Push need an HTTPS origin — reach it via tailscale, not by opening
      # the port. First run: `node src/launcher.js setup` in the plugin dir to
      # mint the token/VAPID keys.
      "victorymt/herdr-mobile-bridge"
      # Info-dense TUI panels (2026-11-20): agent command grid, per-shell
      # progress and a session triage board. Grid downloads a SHA256-checked
      # binary; shell-progress builds with cargo and whosup needs nodejs 22.13+
      # for node:sqlite — all on the installer PATH in herdr.nix.
      "jeffarese/herdr-agent-grid"
      "bayoudhi/herdr-shell-progress"
      "fivetaku/whosup"
      # Suspend one tab (layout + agent sessions) into a parked snapshot and
      # revive it later; python3 stdlib only, no build step.
      "frega/herdr-suspenders"
      # eliasstravik/herdr-agent-progress is macOS-only (platforms=["macos"]):
      # herdr skips its build here, leaving no binary. Checked 2026-11-20.
      # BLOCKED — declared plugins that can never install here, so they are
      # NOT in the list above. Each one costs two failed clones + a 5s retry
      # on every activation and emits a WARN, for a plugin that has never
      # once installed. Uncomment a line once its prerequisite exists:
      #   "furkankly/zoetrope/herdr-plugin"  needs `zoetrope` CLI on PATH
      #     (cargo install zoetrope / brew; NOT in nixpkgs — checked 2026-10-04)
      #   "eugenioenko/ttt/herdr-plugin"     upstream release URL returns
      #     curl (22) 403; asset is gone or gated, not a local PATH problem
      #   "openclaw/crabbox/plugins/herdr"   needs a `crabbox` executable on
      #     PATH (https://crabbox.sh); NOT in nixpkgs — checked 2026-10-04
    ];
  };

  modules.tailscale = {
    enable = true;
    exit = true;
    hostname = "stellar";
    impermanence = true;
  };

  modules.system = {
    ssh = true;
    autoupdate = true;
    cleanup = true;
    hardening = true;
    desktop = true;
    info = {
      hostname = "stellar";
      user = "inti";
      flakePath = "/home/inti/my-little-flake";
    };
  };
  modules.hardware = {
    tpm = true;
    btrfs = true;
    earlyoom = true;
    printing = false;
    usbguard = {
      enable = true;
    };
  };
  modules.frameworks = {
    lix = false;
    nh = true;
    ghtoken = true;
    flakeHub = true;
    homeManager = {
      enable = true;
      variant = "stellar.nix";
    };
    distributed = false;
  };
  # Native builder host (c2r19s1, Ubuntu + rootless nix-portable).
  # Container era over: quick-tunnel hostname NXDOMAIN, container gone.
  # Legacy ssh:// protocol (no remote daemon for ssh-ng). tailscaleIp stays
  # empty until/unless a container transport returns.
  modules.nix-builder-client = {
    # DISABLED 2026-11-01: native builder c2r19s1 (100.64.0.18:2222) unreachable
    # (SSH timeout; container/tunnel gone per line 204 note). Keeps module on for
    # tailscale/cloudfall paths; removes broken ssh:// native entry so rebuild
    # stops falling back to 100+ local cargo source builds (incl. ccm-0.5.0 fail).
    enable = false;
    tailscaleIp = "";
    nativeHost = "";
    nativeUser = "";
    nativePort = 2222;
    nativeHostKey = "";
    nativePublicHostKeyBlob = "";
    # Local builds stay serial: eval alone uses ~6 GB RSS and the box swaps under
    # concurrent builds. This knob also caps the optional remote builder;
    # speedFactor 1 keeps remote non-preferred.
    maxJobs = 1;
    speedFactor = 1;
  };

  modules.yubikey.enable = true;
  modules.adb.enable = true;
  # Auth policy:
  # - first boot (greetd): PIN AND fingerprint, PIN first;
  # - unlock/login: YubiKey, PIN or password (Noctalia verifies fingerprints
  #   itself over D-Bus and unlocks via logind);
  # - polkit and sudo: any single method, fingerprint first.
  # - the TPM PIN also stamps the master key that unlocks the keyrings.
  security.pinpam = {
    auth = {
      enable = true;
      services = [
        "sudo"
        "login"
        "polkit-1"
      ];
    };
    masterKey = {
      enable = true;
      services.login = {
        enable = true;
        # Noctalia claims the reader itself; pam_fprintd here would race for it and
        # add a 5 s delay to every typed unlock.
        successRules = [
          "u2f"
          "pinpam"
          "unix"
        ];
        postAuthRules = [
          "kwallet"
          "gnome_keyring"
          "gnupg"
        ];
      };
    };
  };

  # Fingerprint sorts before PIN in sudo/polkit-1. `login` deliberately has no
  # pam_fprintd rule: Noctalia owns the reader at the lock screen.
  security.pam.services = {
    login.fprintAuth = false;
    sudo.rules.auth.fprintd = {
      order = config.security.pam.services.sudo.rules.auth.u2f.order - 50;
      args = [
        "timeout=5"
        "max-tries=1"
      ];
    };
    polkit-1.rules.auth.fprintd = {
      order = config.security.pam.services.polkit-1.rules.auth.u2f.order - 50;
      args = [
        "timeout=5"
        "max-tries=1"
      ];
    };

    # Two factors at first boot: PIN, then fingerprint OR typed password. PIN
    # is requisite; fingerprint is tried first and, on success, ends the stack.
    # A failed fingerprint (sensor unavailable at boot) falls through to the
    # password. Master-key and keyring stages run after PIN, before the second
    # factor, so both paths get the same wallet unlock. TTY login stays
    # single-factor as a recovery path; fingerprint keeps priority in sudo,
    # polkit-1 and unlock.
    greetd.rules.auth = lib.mkForce {
      pinpam = {
        control = "requisite";
        modulePath = "${config.security.pinpam.package}/lib/security/libpinpam.so";
        order = 10000;
      };
      pinpamMasterKey = {
        control = "optional";
        modulePath = "${config.security.pinpam.package}/lib/security/libpinpam_master_key.so";
        order = 10100;
      };
      gnome_keyring = {
        control = "optional";
        modulePath = "${pkgs.gnome-keyring}/lib/security/pam_gnome_keyring.so";
        order = 10200;
      };
      fprintd = {
        control = "sufficient";
        modulePath = "${config.services.fprintd.package}/lib/security/pam_fprintd.so";
        args = [
          "timeout=10"
          "max-tries=3"
        ];
        order = 10300;
      };
      unix = {
        control = "required";
        modulePath = "${pkgs.pam}/lib/security/pam_unix.so";
        order = 10400;
      };
    };
  };

  # pinpam opens TPM access for the polkit helper as the string "no"; nixpkgs
  # sets the boolean false for the same systemd meaning. Force the boolean so
  # the two definitions don't collide during evaluation.
  systemd.services."polkit-agent-helper@".serviceConfig.PrivateDevices = lib.mkForce false;

  networking.firewall = {
    allowedTCPPorts = [
      #11434
      #1080
      # 33333
      6150
      80
      443
    ];
    #allowedUDPPorts = [
    #];
    # Nym/WARP policy rule 5209 sends unmarked packets through tun1 before
    # Tailscale's table 52 rule 5270, so tailnet SSH never reaches tailscale0.
    # Pin tailnet src/dst to Tailscale's table early; both directions.
    extraCommands = ''
      ${pkgs.iproute2}/bin/ip -4 rule add from 100.64.0.12/32 lookup 52 pref 1 2>/dev/null || true
      ${pkgs.iproute2}/bin/ip -4 rule add to 100.64.0.0/10 lookup 52 pref 2 2>/dev/null || true
      ${pkgs.iproute2}/bin/ip -6 rule add from fd7a:115c:a1e0::c/128 lookup 52 pref 1 2>/dev/null || true
      ${pkgs.iproute2}/bin/ip -6 rule add to fd7a:115c:a1e0::/48 lookup 52 pref 2 2>/dev/null || true
    '';
    extraStopCommands = ''
      ${pkgs.iproute2}/bin/ip -4 rule del from 100.64.0.12/32 lookup 52 pref 1 2>/dev/null || true
      ${pkgs.iproute2}/bin/ip -4 rule del to 100.64.0.0/10 lookup 52 pref 2 2>/dev/null || true
      ${pkgs.iproute2}/bin/ip -6 rule del from fd7a:115c:a1e0::c/128 lookup 52 pref 1 2>/dev/null || true
      ${pkgs.iproute2}/bin/ip -6 rule del to fd7a:115c:a1e0::/48 lookup 52 pref 2 2>/dev/null || true
    '';
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11";
  nixpkgs.config.permittedInsecurePackages = [
    "segger-jlink-qt4-952"
    # Unblocks rebuilds on nixpkgs b4fd65b: radicle-node-1.10.3 is flagged
    # insecure upstream (unencrypted/unauthenticated node traffic). stellar
    # intentionally runs a radicle node (home-manager/core/radicle.nix, rad
    # mirror workflow); same precedent as the segger-jlink entry above.
    "radicle-node-1.10.3"
  ];
  environment.systemPackages = [
    pkgs.xf86_input_wacom
    pkgs.libnotify
    pkgs.synatudor
    pkgs.nss
    pkgs.tcb
    pkgs.dbus

    # Kept agent UX (slim-the-build 2026-10-01 archived the rest, see
    # pkgs/default.nix ARCHIVED note — sources stay in git history).
    pkgs.skillreaper
    pkgs.tmuxlet
    pkgs.agentty
    pkgs.contextzip

    # ── herdr + data pkgs (c0p) ──
    pkgs.herdr
    pkgs.pi-mem
    pkgs.pi-reflect

    # ── additional packages ──
    # pkgs.agent-manager
    pkgs.nh-eval-profile
    pkgs.sops-mcp
    pkgs.nix-mcp
    pkgs.grain
    pkgs.firecrab
  ];
  #services.homed.enable = true;
  # LAPTOP STUFF - NEW
  # AC never sleeps; battery may sleep (owner 2026-09-19): lid-close on
  # external power or docked only locks the screen, never suspends. On
  # battery (undocked, no external power) lid-close suspends.
  # IdleAction stays ignore: logind idle can't split AC/BAT, and no
  # idle daemon runs under Niri — battery idle-suspend is owned by
  # modules/nixos/power.nix (see power policy there).
  services.logind.settings.Login.HandleLidSwitch = "suspend";
  services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";
  services.logind.settings.Login.HandleLidSwitchDocked = "ignore";
  services.logind.settings.Login.IdleAction = "ignore";
  # services.logind.lidSwitchDocked = "ignore";
  # one of "ignore", "poweroff", "reboot", "halt", "kexec", "suspend", "hibernate", "hybrid-sleep", "suspend-then-hibernate", "lock"
  # HandleSuspendKey/HandleHibernateKey intentionally unset: upstream logind
  # defaults (suspend/hibernate) fire on explicit keypress only — manual
  # `systemctl suspend` and the suspend key keep working.

  # Power policy migrated to modules/nixos/power.nix (single location,
  # battery-profiles todo 2): powerManagement.enable, powertop.enable=false
  # (meter only), cpuFreqGovernor powersave base, thermald — all there.

  services.libinput.enable = true;
  # tumbler off: thumbnailer CPU/IO hog on large dirs; file manager works
  # without previews.
  services.tumbler.enable = false;

  hardware.uinput.enable = true;

  # omp `computer` AX tree on Wayland goes through AT-SPI; without this the module
  # sets GTK_A11Y=none and no org.a11y.Bus exists (capabilities().ax=false).
  services.gnome.at-spi2-core.enable = true;

  # WARP was dropped from ip-rotator on 2026-11-15: while NymVPN is up, WARP in
  # proxy mode (SOCKS5 127.0.0.1:40000) is nested inside the Nym tunnel and that
  # path loses ~80% of packets with no IPv4 egress at all. Nym is the only
  # egress now, so the daemon, its firewall port and the proxy-mode
  # ExecStartPost (which used to switch warp-cli to proxy mode) are removed.
  # The RuntimeDirectoryPreserve workaround that used to live here no longer
  # applies.
  services.cloudflare-warp.enable = false;
  # Deploy the failure-notify script to /etc
  environment.etc."failure-notify.sh" = {
    source = ./failure-notify.sh;
    mode = "0755";
  };

  systemd.services."failure-notification@" = {
    description = "Notify, file beads issue, and optionally autofix a failed systemd unit";
    environment = {
      PATH = lib.mkForce "${lib.makeBinPath (
        with pkgs;
        [
          bash
          coreutils
          gnugrep
          gawk
          jq
          libnotify # notify-send
          systemd # journalctl, systemctl, loginctl
          beads # bd
          util-linux # logger (failure-notify.sh log())
        ]
      )}";
      DISPLAY = ":0";
      DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/1000/bus";
      XDG_RUNTIME_DIR = "/run/user/1000";
      SYSTEM_USER = "inti";
    };

    serviceConfig = {
      Type = "oneshot";
      User = "inti";
      ExecStart = "/etc/failure-notify.sh %i";
    };
  };

  # systemd.settings.Manager = ''
  #
  # '';
  #services.envfs.enable = true;
  # dbus defaults on; no explicit knob needed.

  #services.blueman.enable = true;

  #services.lorri.enable = true;
  programs.mosh.enable = true;

  # Configure audit log rotation
  services.logrotate = {
    enable = true;
    # RESOLVED 2026-10-03 (verified): checkConfig runs `logrotate --debug` during
    # activation, which parses every stanza and fails the switch on a syntax
    # error (confirmed: a deliberately bad `rotate notanumber` stanza makes
    # --debug report "bad rotation count" and the activation abort). So a
    # malformed stanza here cannot silently reach a running system.
    extraArgs = [ "--state=/persist/var/lib/logrotate.status" ];
    settings.audit = {
      files = "/var/log/audit/*.log";
      frequency = "daily";
      rotate = 7;
      compress = true;
      delaycompress = true;
      missingok = true;
      notifempty = true;
      create = "640 root root";
      postrotate = ''
        /bin/kill -HUP `cat /var/run/auditd.pid 2> /dev/null` 2> /dev/null || true
      '';
    };

    # warp-svc writes plain rotated files into LogsDirectory=cloudflare-warp.
    # `rotate` caps each FILENAME independently, and cfwarp emits ~8 distinct
    # .txt streams (log, taskdump, connection_stats, …), so 4 copies each
    # reached 99M across 34 files on 2026-10-02 with no directory-level cap.
    # `maxsize` bounds a file the moment it passes the threshold (not just at
    # the next daily check), which matters because the rotator appends every
    # 300s and outran the daily timer. Keep `size` so it still turns over on
    # growth, and drop rotate to 2 so ~8 streams × 3 copies stays bounded.
    settings."cloudflare-warp" = {
      files = "/var/log/cloudflare-warp/*.txt";
      size = "10M";
      maxsize = "20M";
      rotate = 2;
      compress = true;
      delaycompress = true;
      missingok = true;
      notifempty = true;
    };
  };
  systemd.timers.logrotate.timerConfig.RandomizedDelaySec = "15m";

  # NOTE (my-little-flake-8wsp, 2026-09-16): host is Lenovo IdeaPad Flex 5
  # 14IIL05 (DMI product_name 81X1), NOT a ThinkPad. thinkpad_acpi does not
  # load (lsmod empty), /proc/acpi/ibm/fan absent, no hwmon fan*_input/pwm*
  # nodes, `tlp-stat -t` reports "Fan speed = (not available)". Fans are EC
  # auto-controlled; platform_profile + thermald (adaptive) are the only
  # cooling levers. The old `options thinkpad_acpi fan_control=1` +
  # /proc/acpi/ibm/fan udev rule + fan_ctl group were dead config — removed.
  # Do NOT re-add thinkfan/fancontrol (ThinkPad-only / no pwm nodes exist).
  users.users.inti.extraGroups = [
    "video"
    "render"
    "systemd-journal" # failure-notify.sh reads user journal
  ];
  # Workaround: Out of the box, resuming from hibernation will break sounds.
  #             See https://gitlab.freedesktop.org/pulseaudio/pulseaudio/-/issues/766

  boot.extraModprobeConfig = ''
    options snd-hda-intel model=generic
    options snd-hda-intel snd-intel-dspcfg.dsp_driver=1
    blacklist snd_soc_skl

    # Pin the RTL8812AU USB wifi (0bda:8812) to USB2 (HighSpeed): the rtw88
    # USB2->USB3 mode switch powers the MAC off and leaves the bus per
    # switch, and on this stick/port it loops (enumerate USB2 -> switch USB3
    # -> drop -> retry, new device number each cycle; my-little-flake-74qp).
    # switch_usb_mode=N disables the switch (upstream fix rtw88#356/#365).
    # Revert: delete + rebuild + reboot (param is read at module load).
    options rtw88_usb switch_usb_mode=N
  '';

  # Dead thinkpad_acpi fan udev rule removed (8wsp): no /proc/acpi/ibm/fan
  # on IdeaPad 81X1, so the chgrp/chmod RUN lines never fired.
  security = {
    sudo = {
      enable = true;
      wheelNeedsPassword = true;
      execWheelOnly = true;
    };
    #apparmor.enable = true;
    #lockKernelModules = true;
  };

  boot = {
    # Bootloader owned by flake.nix lanzaboote block (systemd-boot mkForce
    # false, configurationLimit=3 there) — no loader knobs here.
    loader.efi.canTouchEfiVariables = true;
    # Plymouth stays off (modules/system forces false for faster boot).
    # Enable "Silent boot"
    consoleLogLevel = 3;

    # Hide the OS choice for bootloaders.
    # It's still possible to open the bootloader list by pressing any key
    # It will just not appear on screen unless a key is pressed
    # loader.timeout = 0;

    # Realtek RTL8812AU USB wifi (0bda:8812) uses the in-kernel rtw88_8812au
    # driver (CONFIG_RTW88_8812AU=m in the cachy kernel). The old
    # out-of-tree rtl8812au package is broken on kernel >= 6.15 and cannot
    # build against the clang-built cachyos kernel (no gcc in the module
    # build env), so it must stay out of extraModulePackages.
    kernelModules = [
      "ideapad_laptop"
      "uinput"
      "rtw88_8812au"
    ];

    kernelParams = [
      "quiet"
      "boot.shell_on_fail"
      "udev.log_priority=3"
      "rd.systemd.show_status=auto"

      # Workaround: i915 0000:00:02.0: [drm] *ERROR* Atomic update failure on pipe A
      #             See https://www.dedoimedo.com/computers/intel-microcode-atomic-update.html
      "i915.enable_psr=0"

      # Workaround: Seems like guc on VT-d is faulty and may also cause GUC: TLB invalidation response timed out.
      #             It will cause random gpu resets under hw video decoding.
      #             See https://wiki.archlinux.org/title/Dell_XPS_16_(9640)#Random_freezes
      "iommu.strict=1"
      "iommu.passthrough=1"
      "i915.enable_guc=3"

      # Workaround: i915 0000:00:02.0: [drm] *ERROR* [CRTC:82:pipe A] flip_done timed out
      #             See https://github.com/pop-os/pop/issues/3130
      "i915.dmc_firmware_path=\"\""
    ];

    kernel.sysctl."vm.swappiness" = 20;
  };
  services.irqbalance.enable = true;

  #nixpkgs.config.packageOverrides = pkgs: {
  #  intel-vaapi-driver = pkgs.intel-vaapi-driver.override { enableHybridCodec = true; };
  #};
  # TODO(iqy): re-evaluate intel-vaapi-driver enableHybridCodec override if video accel regresses

  networking.extraHosts = ''
    127.0.0.2 twitter.com
    127.0.0.2 mobile.twitter.com
    # Sinkholed like its siblings above/below (127.0.0.2 = RFC-loopback
    # blackhole). This line was `wiki.nixos.org nixos.wiki` — no address
    # field at all, so dnsmasq logged "bad address at /etc/hosts line 8" on
    # every start and dropped the entry. Both names it names are covered.
    127.0.0.2 wiki.nixos.org nixos.wiki
    127.0.0.2 picknsave.com
    127.0.0.2 quora.com
  '';

  # The 2026-11-15 nixpkgs bump replaced `services.scx` with `scx_loader`,
  # which owns the per-scheduler flags now. Default mode Auto maps lavd's old
  # `--autopower` to `--autopilot --pinned-slice-us 500`.
  services.scx-loader = {
    enable = true;
    config.default_sched = "scx_lavd";
  };
  # Wayland-first; Xwayland covers X11-only apps (modules/nixos/niri.nix).
  environment.sessionVariables = {
    XDG_SESSION_TYPE = "wayland"; # absolutly force wayland
    QT_QPA_PLATFORM = "wayland";
    NIXOS_OZONE_WL = 1;
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    LIBVA_DRIVER_NAME = "iHD"; # Prefer the modern iHD backend
    VDPAU_DRIVER = "va_gl"; # Only if using libvdpau-va-gl
    # omp TTS uses oto, which dlopens libpulse-simple.so.0 / libasound.so.2 by
    # soname at runtime; store libs are not on the stock loader path. JACK
    # clients use pkgs.pipewire.jack through pw-jack instead.
    LD_LIBRARY_PATH = [
      "${pkgs.alsa-lib}/lib"
      "${pkgs.libpulseaudio}/lib"
    ];
  };
  # services.systemd-lock-handler.enable = true; # TODO(iqy): evaluate for suspend/resume housekeeping tasks
  environment.variables = {
    # Workaround: GPU HANG: ecode 12:1:85dffdfb, in CanvasRenderer [4408]
    #             See https://gitlab.freedesktop.org/mesa/mesa/-/issues/7755
    INTEL_DEBUG = "no32";
  };

  # TPM2 module
  security.tpm2.enable = lib.mkDefault true;
  hardware = {
    # brillo.enable = true;
    cpu.intel.updateMicrocode = true;
    # rasdaemon.enable = lib.mkDefault true;
    graphics = {
      enable = true;
      extraPackages = with pkgs; [
        # Required for modern Intel GPUs (Xe iGPU and ARC)
        intel-media-driver # VA-API (iHD) userspace
        vpl-gpu-rt # oneVPL (QSV) runtime

        # Optional (compute / tooling):
        intel-compute-runtime-legacy1 # OpenCL (NEO) + Level Zero for Arc/Xe
        # NOTE: 'intel-ocl' also exists as a legacy package; not recommended for Arc/Xe.
        libvdpau-va-gl # Only if you must run VDPAU-only apps
      ];
    };
    # hardware.graphics.extraPackages32 = with pkgs.pkgsi686Linux; [ intel-vaapi-driver ];
    firmware = [ pkgs.sof-firmware ];
    # environment.systemPackages = [];
    i2c.enable = lib.mkDefault true; # Touchpad
  };
  # May help services that have trouble accessing /dev/dri (e.g., jellyfin/plex):
  # environment.systemPackages = [  ];
  # NOTE: synatudor is already in environment.systemPackages (above) and
  # systemd.packages (below); the system broker scans system-path, so a
  # separate services.dbus.packages entry only re-registers the identical
  # net.reactivated.TudorHostLauncher service file (-> duplicate-name spam).
  systemd.packages = [
    pkgs.synatudor
    (pkgs.runCommand "toplevel-overrides.conf"
      {
        preferLocalBuild = true;
        allowSubstitutes = false;
      }
      ''
        mkdir -p $out/etc/systemd/system/service.d/
        echo "[Unit]" > $out/etc/systemd/system/service.d/toplevel-overrides.conf
        echo "OnFailure=failure-notification@%n.service" >> $out/etc/systemd/system/service.d/toplevel-overrides.conf
      ''
    )
  ];

  # By default fprintd is activated on the first use.
  # But libfprint-2-tod1-synatudor takes a long time to startup which causes big delays on first authentication attempt.
  # Startup fprintd on boot instead.
  systemd.units."fprintd.service" = {
    wantedBy = [
      "multi-user.target"
    ];
  };
  # wantedBy alone is not enough: fprintd exits after ~30 s idle, so the next
  # lock/sudo pays the daemon + Tudor sensor start again. Stay resident
  # (resume restart below re-warms it).
  systemd.services.fprintd.serviceConfig.ExecStart = [
    ""
    "${config.services.fprintd.package}/libexec/fprintd --no-timeout"
  ];
  # NOTE: post-resume.target does not exist on this system (verified live),
  # so the resume restart goes through the resume hook instead.
  # Tudor teardown wedge (evidence .omo/evidence/10h-run/tudor-diagnosis-2026-09-15.md):
  # two same-second proofs show sleep entry drives fprintd/tudor_host into the
  # close->lock->ABRT path. Restart the stack on resume; harmless when idle
  # (D-Bus activation idles them again). Lockscreen fingerprint stays enabled.
  powerManagement.resumeCommands = ''
    ${pkgs.systemd}/bin/systemctl restart fprintd.service tudor-host-launcher.service
  '';
  services.fprintd = {
    enable = true;
    tod.enable = true;
    tod.driver = pkgs.synatudor;
  };
  services = {
    fwupd.enable = lib.mkDefault true; # Firmware Upgrades. Partially supported.
    hardware.bolt.enable = lib.mkDefault true; # Thunderbolt
  };
  programs.wireshark.dumpcap.enable = true;
  programs.wireshark.enable = true;
  programs.wireshark.usbmon.enable = true;

  xdg.portal = {
    enable = true;
    config = {
      # This host runs niri (wlroots), not KDE, so the kde portal backend is
      # gone. FileChooser resolves to gtk, matching home-manager/stellar.nix
      # xdg.portal.config.niri. Merges with modules/nixos/niri.nix
      # config.common.default.
      common."org.freedesktop.portal.FileChooser" = [ "gtk" ];
    };

    # NOTE: gnome + gtk backends are already pulled into extraPortals by
    # programs.niri (gnome: screencast support; gtk: via wayland-session) —
    # re-listing them here re-registers the identical store path
    # (-> dbus duplicate-name spam). Only backends with no other provider
    # belong here.
    extraPortals = [
      pkgs.xdg-desktop-portal-wlr
      pkgs.xdg-desktop-portal-termfilechooser
    ];
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.allowBroken = true;

  services.locate = {
    enable = true;
    interval = "weekly";
    prunePaths = [
      "/nix/store"
      "/var/cache"
    ];
  };
  services.locate.output = "/var/cache/locatedb";

  environment.localBinInPath = true;

  nixpkgs.config.segger-jlink.acceptLicense = true;

  services.xserver.wacom.enable = true;
  services.iptsd.enable = true;
  programs.xwayland.enable = true;

  programs.localsend.enable = true;
  programs.localsend.openFirewall = true;

  # CachyOS kernel via chaotic-nyx (nyx default = LTO + BORE; the locked nar
  # is served by nyx-cache.chaotic.cx; xddxdd/lantian removed).
  # Verify post-rebuild: zgrep RTW88_8812AU /proc/config.gz (RTL8812AU USB wifi).
  boot.kernelPackages = inputs.chaotic.legacyPackages.x86_64-linux.linuxPackages_cachyos;

  # CachyOS kernel binary cache. Only nyx remains; noctalia is unrelated.
  nix.settings.extra-substituters = [
    "https://nyx-cache.chaotic.cx/"
    "https://noctalia.cachix.org"
  ];
  nix.settings.extra-trusted-public-keys = [
    "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
    "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
  ];
  nix.settings.trusted-substituters = [
    "https://cache.nixos.org/"
    "https://nix-community.cachix.org/"
  ];
  # A dead narinfo must not burn 300s x 5 retries during eval.
  nix.settings.stalled-download-timeout = 60;
  # Direct cap: the builder-client option is inert when that module is disabled.
  nix.settings.max-jobs = lib.mkForce 1;
  nix.settings.cores = 1;

  environment.persistence."/persist" = {
    directories = [
      config.services.immich.mediaLocation
      # config.services.postgresql.dataDir
    ];
    files = [ "/var/cache/locatedb" ];
  };
  # NOTE: sops.secrets."metrics/victoria" decl removed 2026-09-22 (vcmw):
  # zero consumers repo-wide (no .path reference), neededForUsers served
  # nobody. Leftover `metrics.victoria` key still sits in
  # secrets/stellar/secrets.yaml — owner with the age key should delete it
  # via `sops secrets/stellar/secrets.yaml` (SOPS_AGE_KEY was unset here).
}
