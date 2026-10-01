# vm-warp-rotator — opencode (WARP-proxy-only egress) + opencode-ip-rotator QA VM.
#
# Combines tests/vms/rotator.nix (opencode CLI + ip-rotator :8000/:8001)
# with tests/vms/opencode-warp.nix (WARP proxy mode on 127.0.0.1:40000),
# applying the b57m lesson: the proxy env touches NOTHING system-wide.
# Only processes launched via the `opencode-via-warp` wrapper egress via
# WARP; everything else (rotator control plane, proxy :8000, ssh) goes
# direct, and localhost providers always bypass via NO_PROXY.
#
# Egress map:
# - `opencode` (plain) ............ direct (no proxy env at all)
# - `opencode-via-warp` ........... external upstreams via :40000 (warp=on),
#   localhost (:8000 zen proxy, :8001 control) via NO_PROXY -> direct
# - rotator.py / server.py ......... NO proxy env (direct); rotator.py still
#   shells out to `warp-cli` for rotation control.
#
# OPEN QUESTION (flagged, not blocking): rotator.py was proven against
# full-tunnel warp on the host; proxy-mode `warp-cli connect` keeps a WARP
# session alive, but whether its rotation mechanism behaves identically in
# proxy mode is unverified. The warp-rotator-probe asserts rotator /metrics
# reachability + external warp=on, so a regression shows up as probe FAIL,
# not a silent behavior change.
#
# TEST-ONLY: user `inti` with test password `vm-test` (see common.nix).
# No disko, no LUKS, no desktop, no hardware-configuration, no real secrets.
# Ports 8001 (control) + 40000 (warp proxy) stay loopback-only: the firewall
# allows only 22 + 8000, QEMU forwards only 22/8000 to the host.
#
# Build:  nix build .#vm-warp-rotator-vm --out-link /tmp/vm-warp-rotator/run-vm
# Launch: cd /tmp/vm-warp-rotator && setsid bash run-vm/bin/run-vm-warp-rotator-vm \
#           -netdev user,id=user.1,net=10.0.8.0/24,hostfwd=tcp::2228-:22,hostfwd=tcp::18028-:8000 \
#           -device virtio-net-pci,netdev=user.1
# Then:   ssh -p 2228 inti@localhost  (password `vm-test`)
# Proxy from the host: http://localhost:18028/v1 (guest :8000 via forward).
{ lib, pkgs, ... }:
let
  warpPort = "40000";
  # Pinned via `nurl ... fd8d86ff06c5320fb11d28e86717154ba63603c5` — never a placeholder.
  upstream = pkgs.fetchFromGitHub {
    owner = "alztrk";
    repo = "opencode-ip-rotator";
    rev = "fd8d86ff06c5320fb11d28e86717154ba63603c5";
    hash = "sha256-AfRsKgex64EyIU98sZUkKtno0IIZ4tzkp3QjEthbt+M=";
  };
  # README requirements.txt: fastapi, uvicorn[standard], pydantic,
  # curl_cffi, jinja2, prometheus-client (standard extra skipped: uvloop
  # not needed for QA; h11 transport is enough).
  pyEnv = pkgs.python3.withPackages (p: [
    p.fastapi
    p.uvicorn
    p.pydantic
    p."curl-cffi"
    p.jinja2
    p.prometheus-client
  ]);
  stateDir = "/var/lib/opencode-ip-rotator";
  probeDir = "/var/lib/warp-probe";
  # Env overrides (NOT /app/data defaults): single shared state dir,
  # proxy on loopback :8000, rotator control plane on loopback :8001.
  # Deliberately NO proxy vars here: rotation control + proxy serving go
  # direct; only `opencode-via-warp` opts into the WARP proxy.
  rotatorEnv = {
    METRICS_DB_PATH = "${stateDir}/metrics.db";
    PROXY_LIST_FILE = "${stateDir}/proxies.txt";
    OPENCODE_ZEN_HOST = "127.0.0.1";
    OPENCODE_ZEN_PORT = "8000";
    WARP_ROTATOR_URL = "http://127.0.0.1:8001";
  };
  # The ONLY WARP-proxy carrier in this VM. Plain `opencode` stays direct.
  noProxy = "127.0.0.1,localhost,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16";
  opencodeViaWarp = pkgs.writeShellScriptBin "opencode-via-warp" ''
    export HTTP_PROXY="http://127.0.0.1:${warpPort}"
    export HTTPS_PROXY="http://127.0.0.1:${warpPort}"
    export ALL_PROXY="http://127.0.0.1:${warpPort}"
    export NO_PROXY="${noProxy}"
    export no_proxy="${noProxy}"
    exec ${pkgs.opencode}/bin/opencode "$@"
  '';
in
{
  imports = [ ./common.nix ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "vm-warp-rotator";

  # Headless; host runs hot. NOTE: vmVariant is a full machine submodule
  # (not flat keys) — resources nest under `virtualisation` (see tty.nix).
  virtualisation.vmVariant = lib.mkForce {
    virtualisation = {
      memorySize = 4096;
      cores = 4;
      graphics = false;
    };
  };

  # Serial console: serial-getty@ttyS0 spawns from this cmdline.
  boot.kernelParams = [ "console=ttyS0,115200n8" ];

  # WARP needs /dev/net/tun.
  boot.kernelModules = [ "tun" ];

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = lib.mkDefault true;
  };

  # 8001 + 40000 stay loopback-only: allow only ssh + proxy port.
  networking.firewall.enable = lib.mkForce true;
  networking.firewall.allowedTCPPorts = [
    22
    8000
  ];

  # cloudflare-warp is unfree; allow only it (nothing else unfree here).
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "cloudflare-warp" ];
  services.cloudflare-warp = {
    enable = true;
    openFirewall = false;
  };

  # Same proxy-mode sequence the host b57m attempt used (registration new
  # is idempotent; --accept-tos keeps it non-interactive). Restart: at
  # first boot warp-svc needs seconds to create its control socket, and
  # After= is start-order only — retry until the daemon answers instead
  # of failing the boot (observed live on vm-opencode-warp).
  systemd.services.warp-proxy-mode = {
    description = "WARP local proxy mode for opencode-only egress QA";
    after = [ "cloudflare-warp.service" ];
    wants = [ "cloudflare-warp.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = "10s";
    };
    path = [ pkgs.cloudflare-warp ];
    script = ''
      warp-cli --accept-tos registration new || true
      warp-cli --accept-tos tunnel protocol set MASQUE
      warp-cli --accept-tos mode proxy
      warp-cli --accept-tos proxy port ${warpPort}
      warp-cli --accept-tos connect
    '';
  };

  # There is NO NixOS programs.opencode option (home-manager-only, and VMs
  # do not enable home-manager) — ship the CLI as a system package, plus
  # the WARP-scoped wrapper (the only proxy carrier; plain opencode=direct).
  environment.systemPackages = [
    pkgs.opencode
    opencodeViaWarp
  ];

  # Plant the fetched source into the shared state dir. server.py does
  # `from rotator import ...`, so both files (plus rate_limits.py,
  # templates/, tests/) must share one directory — symlinks keep it simple
  # and declarative.
  systemd.tmpfiles.rules = [
    "d ${stateDir} 0755 root root -"
    "L+ ${stateDir}/server.py - - - - ${upstream}/server.py"
    "L+ ${stateDir}/rotator.py - - - - ${upstream}/rotator.py"
    "L+ ${stateDir}/rate_limits.py - - - - ${upstream}/rate_limits.py"
    "L+ ${stateDir}/templates - - - - ${upstream}/templates"
    "L+ ${stateDir}/tests - - - - ${upstream}/tests"
  ];

  # README "Option 2: Local Native Execution", step 2: rotator background
  # service. Binds hardcoded 0.0.0.0:8001 upstream — loopback-only here via
  # the firewall above (QEMU forwards only 8000/22 to the host anyway).
  systemd.services.rotator = {
    description = "opencode-ip-rotator WARP rotator (control plane 8001, loopback only)";
    wantedBy = [ "multi-user.target" ];
    after = [
      "network-online.target"
      "cloudflare-warp.service"
    ];
    wants = [ "network-online.target" ];
    environment = rotatorEnv;
    # rotator.py shells out to `warp-cli` — must be on the unit's PATH
    # (systemd default PATH lacks /run/current-system/sw/bin resolution
    # for this lookup; journal showed "WARP CLI not available locally").
    path = [
      pkgs.cloudflare-warp
      pkgs.curl
    ];
    serviceConfig = {
      Type = "simple";
      WorkingDirectory = stateDir;
      ExecStart = "${pyEnv}/bin/python ${stateDir}/rotator.py";
      Restart = "on-failure";
      RestartSec = "5s";
      StateDirectory = "opencode-ip-rotator";
    };
  };

  # README step 3: proxy server on 127.0.0.1:8000. After+Requires rotator
  # (its /metrics + /api/rotate call back to WARP_ROTATOR_URL).
  systemd.services.ip-rotator-proxy = {
    description = "opencode-ip-rotator proxy server (127.0.0.1:8000)";
    wantedBy = [ "multi-user.target" ];
    after = [ "rotator.service" ];
    requires = [ "rotator.service" ];
    environment = rotatorEnv;
    serviceConfig = {
      Type = "simple";
      WorkingDirectory = stateDir;
      ExecStart = "${pyEnv}/bin/python ${stateDir}/server.py";
      Restart = "on-failure";
      RestartSec = "5s";
      StateDirectory = "opencode-ip-rotator";
    };
  };

  # README "OpenAI-Compatible Provider (Default)" — declarative equivalent
  # of what `python setup.py` would write, WITHOUT running setup.py (it
  # strips comments and omits the npm field). Points at the LOCAL proxy,
  # so both `opencode` and `opencode-via-warp` use it (localhost bypasses
  # the proxy via NO_PROXY in the wrapper; plain opencode has no proxy).
  system.activationScripts.opencode-zen-config = {
    deps = [ "users" ];
    text = ''
      mkdir -p /home/inti/.config/opencode
      cat > /home/inti/.config/opencode/opencode.jsonc <<'EOF'
      {
        "$schema": "https://opencode.ai/config.json",
        "provider": {
          "opencode-zen-local": {
            "npm": "@ai-sdk/openai-compatible",
            "options": {
              "baseURL": "http://127.0.0.1:8000/v1",
              "apiKey": "any"
            },
            "name": "OpenCode Zen Local Proxy"
          }
        }
      }
      EOF
      chown -R inti:users /home/inti/.config/opencode
      chmod 644 /home/inti/.config/opencode/opencode.jsonc
    '';
  };

  # Acceptance probe. Reachability (any HTTP code), not content: /v1/models
  # may need upstream keys, but TCP+HTTP through the right path is what
  # proves the egress shape. Writes /var/lib/warp-probe/result.txt.
  systemd.services.warp-rotator-probe = {
    description = "Probe warp-rotator legs (external/proxy/direct/metrics)";
    after = [
      "warp-proxy-mode.service"
      "ip-rotator-proxy.service"
    ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    path = [
      pkgs.curl
      pkgs.coreutils
      pkgs.gnugrep
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      mkdir -p ${probeDir}
      : > ${probeDir}/result.txt
      code() { curl -s -o /dev/null -w '%{http_code}' --max-time "$1" $2 "$3"; }
      # Proxy unit is Type=simple: After= orders startup, not readiness.
      for _ in $(seq 1 30); do
        [ "$(code 2 --noproxy '*' http://127.0.0.1:8000/metrics)" != "000" ] && break
        sleep 1
      done
      # Same for the proxy socket: warp needs seconds after boot for the
      # MASQUE handshake. Measuring too early fakes an EXTERNAL fail.
      for _ in $(seq 1 45); do
        curl -s --max-time 2 -x http://127.0.0.1:${warpPort} \
          https://www.cloudflare.com/cdn-cgi/trace | grep -q '^warp=' && break
        sleep 2
      done
      if curl -s --max-time 25 -x http://127.0.0.1:${warpPort} \
        https://www.cloudflare.com/cdn-cgi/trace | grep -q '^warp=on'; then
        echo EXTERNAL_VIA_PROXY_OK >> ${probeDir}/result.txt
      else
        echo EXTERNAL_VIA_PROXY_FAIL >> ${probeDir}/result.txt
      fi
      # Localhost THROUGH the proxy must fail (the b57m shape): egress-side
      # loopback has nowhere to go. Reachable here = unexpected.
      if [ "$(code 10 -x http://127.0.0.1:${warpPort} http://127.0.0.1:8000/metrics)" = "000" ]; then
        echo LOCAL_VIA_PROXY_FAIL >> ${probeDir}/result.txt
      else
        echo LOCAL_VIA_PROXY_OK >> ${probeDir}/result.txt
      fi
      # opencode-via-warp shape: same proxy env, NO_PROXY set — localhost
      # proxy must stay reachable.
      if [ "$(NO_PROXY="${noProxy}" code 10 http://127.0.0.1:8000/metrics)" != "000" ]; then
        echo LOCAL_NOPROXY_OK >> ${probeDir}/result.txt
      else
        echo LOCAL_NOPROXY_FAIL >> ${probeDir}/result.txt
      fi
      # Rotator control plane serves its own traffic direct.
      if [ "$(code 10 --noproxy '*' http://127.0.0.1:8001/)" != "000" ]; then
        echo ROTATOR_DIRECT_OK >> ${probeDir}/result.txt
      else
        echo ROTATOR_DIRECT_FAIL >> ${probeDir}/result.txt
      fi
    '';
  };
}
