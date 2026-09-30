# vm-opencode-warp — per-app WARP proxy QA VM (VM-first for the b57m failure).
#
# Reproduces the host incident in-guest: warp-cli proxy mode on
# 127.0.0.1:40000 serves external URLs fine (warp=on), but an app whose
# providers live on localhost (like opencode's rotator-vm :18024 /
# my-opencode :8080) cannot reach them THROUGH the egress proxy — the
# traffic has nowhere to go egress-side. The in-guest probe asserts all
# three legs so any future fix design must flip them deliberately.
#
# Expected result file (/var/lib/warp-probe/result.txt):
#   EXTERNAL_VIA_PROXY_OK  (external URL through :40000 -> warp=on)
#   LOCAL_VIA_PROXY_FAIL   (localhost provider through :40000 -> fails; THE BUG)
#   LOCAL_DIRECT_OK        (localhost provider with proxy bypassed -> 200)
#   LOCAL_NOPROXY_OK       (localhost provider via proxy URL but NO_PROXY set
#                           -> 200; the fix shape any host design must use)
#   FULLENV_EXTERNAL_OK    (leg 5: full proxy env + comprehensive NO_PROXY,
#                           external still egresses via WARP -> warp=on)
#   FULLENV_LOCAL_OK       (leg 6: same env, localhost provider -> 200; the
#                           complete routing shape a host design needs)
#
# TEST-ONLY: user `inti` with test password `vm-test` (see common.nix).
# No disko, no LUKS, no desktop, no hardware-configuration, no real secrets.
# Port 40000 stays loopback-only: firewall allows only 22, QEMU forwards
# only 22 to the host.
{ lib, pkgs, ... }:
let
  warpPort = "40000";
  providerPort = "18024";
  stateDir = "/var/lib/warp-probe";
  # Minimal OpenAI-style stub: enough to prove TCP+HTTP reachability of a
  # localhost provider, mirroring what opencode calls on :18024/:8080.
  fakeProvider = pkgs.writeShellScriptBin "fake-provider" ''
    exec ${pkgs.python3}/bin/python3 - "$@" <<'PY'
    import sys
    from http.server import BaseHTTPRequestHandler, HTTPServer
    class H(BaseHTTPRequestHandler):
        def do_GET(self):
            body = b'{"data":[{"id":"test-model"}]}'
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        def log_message(self, *a):
            pass
    HTTPServer(("127.0.0.1", ${providerPort}), H).serve_forever()
    PY
  '';
  proxyEnv = {
    HTTP_PROXY = "http://127.0.0.1:${warpPort}";
    HTTPS_PROXY = "http://127.0.0.1:${warpPort}";
    ALL_PROXY = "http://127.0.0.1:${warpPort}";
  };
in
{
  imports = [ ./common.nix ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "vm-opencode-warp";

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

  # 40000 + provider stay loopback-only: allow only ssh.
  networking.firewall.enable = lib.mkForce true;
  networking.firewall.allowedTCPPorts = [ 22 ];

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
  # of failing the boot (observed live: os error 2 on first attempt).
  systemd.services.warp-proxy-mode = {
    description = "WARP local proxy mode for per-app egress QA";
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

  # Localhost provider stub (stands in for opencode's :18024/:8080).
  systemd.services.fake-provider = {
    description = "Localhost provider stub (127.0.0.1:${providerPort})";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${lib.getExe fakeProvider}";
      Restart = "on-failure";
      RestartSec = "5s";
      DynamicUser = true;
    };
  };

  # Three-leg probe. Writes machine-readable PASS/FAIL lines; the guest
  # SSH acceptance reads this file (no guest-side guessing).
  systemd.services.warp-proxy-probe = {
    description = "Probe WARP proxy legs (external/localhost/direct)";
    after = [
      "warp-proxy-mode.service"
      "fake-provider.service"
    ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    environment = proxyEnv;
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
      mkdir -p ${stateDir}
      : > ${stateDir}/result.txt
      # Provider is Type=simple: After= orders startup, not readiness.
      # Wait for the port before measuring (else LOCAL legs misreport).
      for _ in $(seq 1 30); do
        curl -s --max-time 2 --noproxy '*' \
          http://127.0.0.1:${providerPort}/v1/models | grep -q 'test-model' && break
        sleep 1
      done
      # Same for the proxy itself: warp needs seconds after boot to finish
      # the MASQUE handshake and open :40000. Measuring too early fakes an
      # EXTERNAL fail, so wait for the socket (cap ~90s, then record truth).
      for _ in $(seq 1 45); do
        curl -s --max-time 2 -x http://127.0.0.1:${warpPort} \
          https://www.cloudflare.com/cdn-cgi/trace | grep -q '^warp=' && break
        sleep 2
      done
      if curl -s --max-time 25 -x http://127.0.0.1:${warpPort} \
        https://www.cloudflare.com/cdn-cgi/trace | grep -q '^warp=on'; then
        echo EXTERNAL_VIA_PROXY_OK >> ${stateDir}/result.txt
      else
        echo EXTERNAL_VIA_PROXY_FAIL >> ${stateDir}/result.txt
      fi
      if curl -s --max-time 10 -x http://127.0.0.1:${warpPort} \
        http://127.0.0.1:${providerPort}/v1/models | grep -q 'test-model'; then
        echo LOCAL_VIA_PROXY_OK >> ${stateDir}/result.txt
      else
        echo LOCAL_VIA_PROXY_FAIL >> ${stateDir}/result.txt
      fi
      # Leg 3 must BYPASS the proxy: this unit's environment carries the
      # proxy vars (like opencode's did), so a bare curl would repeat leg 2.
      if curl -s --max-time 10 --noproxy '*' \
        http://127.0.0.1:${providerPort}/v1/models | grep -q 'test-model'; then
        echo LOCAL_DIRECT_OK >> ${stateDir}/result.txt
      else
        echo LOCAL_DIRECT_FAIL >> ${stateDir}/result.txt
      fi
      # Leg 4 validates the fix shape: same proxy env, but NO_PROXY set —
      # the only form in which localhost providers survive a proxy env.
      if NO_PROXY="127.0.0.1,localhost,::1" curl -s --max-time 10 \
        http://127.0.0.1:${providerPort}/v1/models | grep -q 'test-model'; then
        echo LOCAL_NOPROXY_OK >> ${stateDir}/result.txt
      else
        echo LOCAL_NOPROXY_FAIL >> ${stateDir}/result.txt
      fi
      # Legs 5-6: the complete variant — full proxy env as an app would see
      # it, plus comprehensive NO_PROXY (loopback + link-local + RFC1918).
      # External must still egress via WARP, localhost must stay direct.
      export NO_PROXY="127.0.0.1,localhost,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"
      # No -x flag here: the env proxy must carry external traffic on its
      # own (the exact shape an app sees), with NO_PROXY sparing localhost.
      if curl -s --max-time 25 \
        https://www.cloudflare.com/cdn-cgi/trace | grep -q '^warp=on'; then
        echo FULLENV_EXTERNAL_OK >> ${stateDir}/result.txt
      else
        echo FULLENV_EXTERNAL_FAIL >> ${stateDir}/result.txt
      fi
      if curl -s --max-time 10 \
        http://127.0.0.1:${providerPort}/v1/models | grep -q 'test-model'; then
        echo FULLENV_LOCAL_OK >> ${stateDir}/result.txt
      else
        echo FULLENV_LOCAL_FAIL >> ${stateDir}/result.txt
      fi
    '';
  };
}
