# ip-rotator hermetic VM test (tiered-test-vms convention, tests/vms/*).
#
# Runs the REAL fork (hosts/stellar/services/ip-rotator-src) against the
# scriptable fake upstream INSIDE a guest. No live Zen, no WARP, no quota, no
# host /nix/store coupling beyond the closure being built.
#
# This closes the fidelity gap that made tests/vms/rotator.nix and
# warp-rotator.nix misleading: both of those fetch UPSTREAM alztrk and (in
# warp-rotator's case) plant upstream's server.py into the state dir, so they
# validate a different codebase than production deploys.
#
# Invoke: nix build .#checks.x86_64-linux.ip-rotator
{ pkgs, ... }:

let
  pyEnv = pkgs.python3.withPackages (p: [
    p.fastapi
    p.uvicorn
    p.pydantic
    p."curl-cffi"
    p.jinja2
    p.prometheus-client
    p.websockets
    p.requests
  ]);
  # The fork under test, exactly as vendored for production.
  fork = ../../hosts/stellar/services/ip-rotator-src;
  harness = ../ip-rotator;
  scenarios = builtins.readDir ./scenarios;
  scenarioNames = builtins.filter (n: n != "README.md") (builtins.attrNames scenarios);
in
pkgs.testers.nixosTest {
  name = "ip-rotator";
  nodes.machine = {
    # NOTE: deliberately does NOT import tests/vms/common.nix. That module is the
    # base for interactive, secret-bearing VMs (it pulls in sops.*, which needs
    # the sops-nix module, plus a test user and keys). An automated check needs
    # none of it; keeping the node minimal is what makes this hermetic.
    nixpkgs.hostPlatform = "x86_64-linux";
    networking.hostName = "vm-ip-rotator";

    environment.systemPackages = [ pyEnv ];

    # Same budget class the tiered-test-vms policy mandates for small guests:
    # 2048M / 2 cores, headless. This is a logic/integration test, not a desktop.
    virtualisation.memorySize = 2048;
    virtualisation.cores = 2;
    virtualisation.graphics = false;

    # The fork and the harness as real paths in the guest, so the test runs the
    # same bytes production ships rather than a copy that can drift.
    system.activationScripts.ip-rotator-test-files = ''
      mkdir -p /opt/ip-rotator
      cp -r ${fork} /opt/ip-rotator/fork
      chmod -R u+w /opt/ip-rotator/fork
      cp -r ${harness} /opt/ip-rotator/harness
      chmod -R u+w /opt/ip-rotator/harness
    '';
  };

  testScript = ''
    PYTHON = "${pyEnv}/bin/python"
    SCENARIOS = ${builtins.toJSON scenarioNames}
  ''
  + builtins.replaceStrings [ "\r" ] [ "" ] (builtins.readFile ./test_script.py);
}
