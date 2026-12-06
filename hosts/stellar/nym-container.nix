{ pkgs, lib, inputs, ... }:

let
  name = "nymvpn";
  hostAddr = "192.168.101.1";
  localAddr = "192.168.101.10";
  subnet = "192.168.101.0/24";
  hostState = "/var/lib/nym-vpnd";
  seedMount = "/host-nym-state";
  containerState = "/var/lib/nym-vpnd";
  persistedState = "/var/lib/nymvpn-egress";
  nym = "${pkgs.nym-vpn-core}/bin/nym-vpnc";
in
{
  boot.enableContainers = true;
  environment.persistence."/persist".directories = [ persistedState ];

  # Uplink-agnostic egress for the container nets, like session-sandbox: the
  # host's Nym tunnel is the default route, so MASQUERADE without -o.
  networking.firewall.extraCommands = ''
    ${pkgs.iptables}/bin/iptables -t nat -C POSTROUTING -s ${subnet} -j MASQUERADE 2>/dev/null \
      || ${pkgs.iptables}/bin/iptables -t nat -A POSTROUTING -s ${subnet} -j MASQUERADE
  '';
  networking.firewall.extraStopCommands = ''
    ${pkgs.iptables}/bin/iptables -t nat -D POSTROUTING -s ${subnet} -j MASQUERADE 2>/dev/null || true
  '';

  # net.ipv4.conf.all.arp_ignore=2 (host-wide, not set by this flake) makes
  # both ends of this /32 point-to-point veth refuse to answer ARP for each
  # other (mode 2 requires the requester to share a configured subnet, which
  # a /32 never has). Observed: ping and ICMP replies silently vanish in
  # both directions even though nftables accepts everything and routing is
  # correct. Pin permanent neighbor entries on both ends instead of touching
  # the global sysctl (that would weaken anti-spoofing hardening elsewhere).
  systemd.services."nymvpn-static-neigh" = {
    description = "Pin ARP for the nymvpn veth pair (arp_ignore=2 blocks real resolution on /32 links)";
    after = [ "container@${name}.service" ];
    bindsTo = [ "container@${name}.service" ];
    wantedBy = [ "container@${name}.service" ];
    path = [
      pkgs.iproute2
      pkgs.util-linux
      pkgs.systemd
      pkgs.coreutils
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      for i in $(seq 1 30); do
        [ -e /sys/class/net/ve-${name} ] && break
        sleep 1
      done
      HOSTMAC=$(cat /sys/class/net/ve-${name}/address)
      LEADER=$(machinectl show ${name} -p Leader --value)
      CONTMAC=""
      for i in $(seq 1 30); do
        CONTMAC=$(nsenter --net="/proc/$LEADER/ns/net" --mount="/proc/$LEADER/ns/mnt" -- cat /sys/class/net/eth0/address 2>/dev/null || true)
        [ -n "$CONTMAC" ] && break
        sleep 1
      done
      [ -n "$CONTMAC" ] || { echo "nymvpn-static-neigh: container eth0 never appeared" >&2; exit 1; }
      ip neigh replace ${localAddr} lladdr "$CONTMAC" nud permanent dev ve-${name}
      nsenter --net="/proc/$LEADER/ns/net" -- ip neigh replace ${hostAddr} lladdr "$HOSTMAC" nud permanent dev eth0
    '';
  };

  # 127.0.0.1:8000 for host clients (omp, opencode, quickask, dashy): the proxy lives in the
  # container at ${localAddr}:8000. A userspace forwarder, not nat DNAT, because the nat `output`
  # chain skips 127.0.0.0/8, so a container port forwarded to host loopback never answers.
  systemd.sockets.ip-rotator-forward = {
    wantedBy = [ "sockets.target" ];
    listenStreams = [ "127.0.0.1:8000" ];
  };
  systemd.services.ip-rotator-forward = {
    description = "Forward host 127.0.0.1:8000 to the ip-rotator proxy in the ${name} container";
    serviceConfig = {
      ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd ${localAddr}:8000";
      DynamicUser = true;
      PrivateTmp = true;
    };
  };

  containers.${name} = {
    autoStart = true;
    privateNetwork = true;
    enableTun = true;
    hostAddress = hostAddr;
    localAddress = localAddr;
    bindMounts = {
      ${seedMount} = {
        hostPath = hostState;
        isReadOnly = true;
      };
      ${containerState} = {
        hostPath = persistedState;
        isReadOnly = false;
      };
    };
    config =
      { ... }:
      {
        imports = [ inputs.ip-rotator.nixosModules.default ];

        # nym-vpn-core (and its polkit policy) come from the host's overlays;
        # plain container nixpkgs does not have them.
        nixpkgs.pkgs = pkgs;
        system.stateVersion = "25.11";
        networking.hostName = "nymvpn";
        # WRONG EARLIER FIX (2026-12-05, f0769fe8): useHostResolvConf=false
        # does NOT stop this. The actual culprit is nixpkgs's host-side
        # nixos-container start script, which unconditionally does
        # `cp --remove-destination /etc/resolv.conf "$root/etc/resolv.conf"`
        # on every container (re)start — no option gates it (nixpkgs#162686).
        # It snapshots whatever the HOST's resolv.conf says at that exact
        # moment, which can be a transient/unsettled value seconds into
        # boot (observed 2026-12-05: a dead 127.x stub frozen in after a
        # cold reboot, while the host's own resolver was fine moments
        # later). A manual container restart only "fixes" it by luck, when
        # the host's file happens to be stable at that instant. The
        # `nymvpn-fix-resolv` service below re-asserts a static resolver
        # after boot so the guest never depends on that snapshot's timing.
        networking.useHostResolvConf = false;
        networking.nameservers = [ "1.1.1.1" ];
        # Actual culprit for the flapping below: NixOS's own openresolv
        # integration (default-enabled) re-triggers a "resolvconf update"
        # job every time /etc/resolv.conf changes, regenerating it from its
        # own registered interface entries (which held the same dead 127.x
        # stub) and fighting the nymvpn-fix-resolv guard in a live loop.
        # Disabling it removes the opponent; the guard below then only has
        # to beat the host's one-shot cp once per boot, not forever.
        networking.resolvconf.enable = false;
        # The container's own networking.firewall (standard NixOS, distinct
        # from nym-vpnd's "inet nym" killswitch table) drops unsolicited
        # inbound connections by default; 8000 is the ip-rotator proxy,
        # reached from the host at this container's own address.
        networking.firewall.allowedTCPPorts = [ 8000 ];
        environment.systemPackages = [
          pkgs.nym-vpn-core
          pkgs.nym-vpnd-polkit-policy
        ];

        security.polkit = {
          enable = true;
          # nixos-container run enters as root; the host rule only allows inti.
          extraConfig = ''
            polkit.addRule(function(action, subject) {
              if (action.id == "com.nymvpn.vpnd.unix-access" && subject.user == "root") {
                return polkit.Result.YES;
              }
            });
          '';
        };

        systemd.services.nym-vpnd = {
          description = "nym-vpnd daemon (container)";
          wantedBy = [ "multi-user.target" ];
          before = [ "network-online.target" ];
          after = [
            "NetworkManager.service"
            "systemd-resolved.service"
          ];
          path = [
            pkgs.iproute2
            pkgs.iptables
            pkgs.nftables
            pkgs.coreutils
          ];
          startLimitBurst = 6;
          startLimitIntervalSec = 24;
          serviceConfig = {
            ExecStart = "${pkgs.nym-vpn-core}/bin/nym-vpnd -v run-as-service";
            Restart = "always";
            RestartSec = 2;
            AmbientCapabilities = [
              "CAP_NET_ADMIN"
              "CAP_NET_RAW"
              "CAP_NET_BIND_SERVICE"
            ];
            CapabilityBoundingSet = [
              "CAP_NET_ADMIN"
              "CAP_NET_RAW"
              "CAP_NET_BIND_SERVICE"
            ];
            NoNewPrivileges = false;
            PrivateNetwork = false;
          };
        };

        systemd.services.nymvpn-seed-state = {
          description = "Copy host Nym account state into the container once";
          wantedBy = [ "multi-user.target" ];
          before = [ "nym-vpnd.service" ];
          requiredBy = [ "nym-vpnd.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            install -d -m 0700 ${containerState}
            if [ ! -e ${containerState}/.seeded ]; then
              cp -a ${seedMount}/. ${containerState}/
              touch ${containerState}/.seeded
            fi
          '';
        };

        systemd.services.nymvpn-connect = {
          description = "Connect the container's distinct Nym device";
          after = [ "nym-vpnd.service" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            TimeoutStartSec = "5min";
            Restart = "on-failure";
            RestartSec = 5;
          };
          script = ''
            NYM=${nym}
            if [ ! -e ${containerState}/.device-reset ]; then
              "$NYM" disconnect >/dev/null 2>&1 || true
              "$NYM" device reset
              touch ${containerState}/.device-reset
            fi
            # A pin lives in the persisted daemon state; clear whatever an earlier allow-list left.
            "$NYM" gateway set --entry-random --exit-random
            "$NYM" connect -w
            "$NYM" lan set allow
          '';
        };

        # UPDATE (still 2026-12-06): a plain one-shot write wasn't enough
        # either — /etc/resolv.conf kept reverting to a dead 127.x stub
        # (group owner `resolvconf`, mtime moving) seconds after this unit
        # wrote it, even though nothing in `systemctl list-units --state
        # running` owns DNS. Root cause not fully pinned down (openresolv
        # present per `which resolvconf`; likely triggered by nspawn's own
        # resolv-conf handling or the guest's network-local-commands
        # calling `resolvconf -u` against a stale registered entry) — not
        # worth chasing further. Fix reactively instead: a path unit
        # re-triggers this oneshot on every write to the file, converging
        # back to the static value within fractions of a second no matter
        # what else touches it.
        systemd.services.nymvpn-fix-resolv = {
          description = "Re-pin resolv.conf whenever something else rewrites it (see comment above networking.nameservers)";
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
          };
          script = ''
            want="nameserver 1.1.1.1"
            if [ "$(cat /etc/resolv.conf 2>/dev/null)" != "$want" ]; then
              printf '%s\n' "$want" > /etc/resolv.conf
            fi
          '';
        };
        systemd.paths.nymvpn-fix-resolv = {
          wantedBy = [ "multi-user.target" ];
          pathConfig.PathModified = "/etc/resolv.conf";
        };

        # ip-rotator proxy + rotator, now native inside this container (no
        # tinyproxy bridge needed: proxy.js's outbound HTTPS already rides
        # this container's own Nym tunnel as its default route).
        systemd.services.ip-rotator-proxy.environment.PROXY_HOST = lib.mkForce "0.0.0.0";
        # No exit-country pin (owner's call, 2026-12-06). The 9-country allow-list starved
        # nym-vpnd: on a pinned GB exit 6 of its 13 gateways were blacklisted for failed
        # registration and the tunnel sat in ConnectionAttemptsExceeded for hours. Rotations are
        # plain reconnects onto Nym's random exit (NYM_EXIT_COUNTRIES stays empty in the module).
      };
  };
}
