# Test harness for the nixos-rebuild-agent phase-tracking scripts.
# Extracts the ExecStart / ExecStopPost / nixos-rebuild-phase bodies VERBATIM
# from modules/nixos/passless.nix (single source of truth, no drift), stubs
# out systemd / nixos-rebuild / ssh, and emits runnable scripts.
# Run scenarios via run-tests.sh next to this file.
let
  flake = builtins.getFlake "path:/home/inti/my-little-flake";
  pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  lib = pkgs.lib;
  src = builtins.readFile "/home/inti/my-little-flake/modules/nixos/passless.nix";
  inherit (lib.strings) splitString replaceStrings;

  # Everything between `marker` and the first `terminator` after it.
  slice =
    marker: terminator: text:
    let
      parts = splitString marker text;
      parts' =
        assert builtins.length parts == 2;
        parts;
      parts2 = splitString terminator (builtins.elemAt parts' 1);
      parts2' =
        assert builtins.length parts2 >= 2;
        parts2;
    in
    builtins.head parts2';

  agentRaw =
    slice "pkgs.writeShellScript \"nixos-rebuild-agent-start\" ''\n" "\n              '';\n"
      src;
  stopRaw = slice "pkgs.writeShellScript \"nixos-rebuild-agent-stop\" ''\n" "\n            '';\n" src;
  helperRaw = slice "pkgs.writeShellScriptBin \"nixos-rebuild-phase\" ''\n" "\n        '';\n" src;

  # readFile gives the RAW source: nix's `''$` string escapes are still in
  # place. Unescape them the way nix evaluation would before handing the
  # body text to writeShellScript (which does not re-interpret escapes).
  # Every `''$` in these bodies is a bash `${...}`.
  unescape = replaceStrings [ "''$" ] [ "$" ];

  # --- stubs ---------------------------------------------------------------

  edgeSnapshot = pkgs.writeShellScriptBin "edge-snapshot" "echo dummy-edge";

  # systemctl: is-active -> inactive(3); systemd-notify: logs STATUS lines.
  fakeSystemd = pkgs.runCommand "fake-systemd" { } ''
    mkdir -p $out/bin
    cat > $out/bin/systemctl <<'EOF'
    #!${pkgs.bash}/bin/bash
    case "$1" in
      is-active) exit 3 ;;
      *) echo "systemctl-stub: $*"; exit 0 ;;
    esac
    EOF
    cat > $out/bin/systemd-notify <<'EOF'
    #!${pkgs.bash}/bin/bash
    if [ -n "''${NOTIFY_LOG:-}" ]; then
      printf '%s\n' "$*" >> "$NOTIFY_LOG"
    fi
    exit 0
    EOF
    chmod +x $out/bin/systemctl $out/bin/systemd-notify
  '';

  # Emits the exact stderr/stderr marker shapes seen on this box
  # (nix 2.34 plan/build lines, rust switch-to-configuration lines,
  # nixos-rebuild-ng's "Done. The new configuration is").
  stubRebuild = pkgs.writeShellScriptBin "rebuild-stub" ''
    case "''${SCENARIO:-full}" in
      evalfail)
        echo "warning: eval-only failure"
        exit ''${TEST_RC:-3}
        ;;
      buildfail)
        echo "these 3 derivations will be built:"
        echo "building '/nix/store/abc-hello-2.12.drv'..."
        exit ''${TEST_RC:-2}
        ;;
      full)
        echo "warning: nix eval warning"
        echo "these 3 derivations will be built:"
        echo "  /nix/store/abc-hello-2.12.drv"
        echo "  /nix/store/def-coreutils-9.11.drv"
        echo "  /nix/store/ghi-rustc-1.0.drv"
        echo "building '/nix/store/abc-hello-2.12.drv'..."
        echo "cargo build log line"
        echo "building '/nix/store/def-coreutils-9.11.drv' on 'ssh://builder'"
        echo "copying path '/nix/store/xyz-libs' from 'https://cache.nixos.org'..."
        echo "building '/nix/store/ghi-rustc-1.0.drv'..."
        echo "switching to system configuration /nix/store/new-system"
        echo "activating the configuration..."
        echo "stopping the following units:"
        echo "restarting the following units: foo.service"
        echo "starting the following units: bar.service"
        echo "the following new units were started: bar.service"
        echo "finished switching to system configuration /nix/store/new-system"
        printf 'Done. The new configuration is '
        echo "/nix/store/new-system"
        exit ''${TEST_RC:-0}
        ;;
    esac
  '';

  agentScript =
    replaceStrings
      [
        "\${pkgs.coreutils}"
        "\${pkgs.systemd}"
        "\${pkgs.util-linux}"
        "\${edgeSnapshot}"
        "\${flake}"
        "\${rebuild}"
        "\${config.networking.hostName}"
      ]
      [
        "${pkgs.coreutils}"
        "${fakeSystemd}"
        "${pkgs.util-linux}"
        "${edgeSnapshot}"
        "/tmp/opencode/phase-test/fakeflake"
        "${stubRebuild}/bin/rebuild-stub switch"
        "stellar"
      ]
      (unescape agentRaw);

  stopScript =
    replaceStrings [ "\${pkgs.gnugrep}" "\${pkgs.coreutils}" ] [ "${pkgs.gnugrep}" "${pkgs.coreutils}" ]
      (unescape stopRaw);

  helperScript = replaceStrings [ "\${pkgs.coreutils}" ] [ "${pkgs.coreutils}" ] (unescape helperRaw);
in
{
  agent = pkgs.writeShellScript "nixos-rebuild-agent-test" agentScript;
  stop = pkgs.writeShellScript "nixos-rebuild-agent-stop-test" stopScript;
  helper = pkgs.writeShellScriptBin "nixos-rebuild-phase" helperScript;
}
