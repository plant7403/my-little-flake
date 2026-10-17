"""NixOS test driver for the ip-rotator hermetic checks.

Kept in its own file (read with builtins.readFile) because a Nix indented
string strips leading whitespace, which silently re-indents embedded Python
and produces diagnostics that look like a driver bug.
"""

import json

start_all()
machine.wait_for_unit("multi-user.target")

# Prove the fork is under test BEFORE trusting any result: the whole point of
# this harness is that it runs the vendored fork, not upstream alztrk.
machine.succeed("test -f /opt/ip-rotator/fork/server.py")
machine.succeed("grep -q PROBE_CANDIDATE_MODELS /opt/ip-rotator/fork/server.py")

results = {}
for scenario in SCENARIOS:
    result = machine.succeed(
        "cd /opt/ip-rotator/harness && "
        "IP_ROTATOR_SRC=/opt/ip-rotator/fork "
        "timeout 900 " + PYTHON + " run_checks.py scenarios/" + scenario,
        timeout=1000,
    )
    results[scenario] = "pass"
    print(scenario + ":")
    print(result)

print("ip-rotator scenarios passed: " + json.dumps(results))
