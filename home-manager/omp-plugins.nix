{
  config,
  lib,
  pkgs,
  ...
}:
let
  # OMP plugins installed idempotently on activation (same pattern as omp-knowledge).
  # Node 24 matches better-sqlite3 ABI used by omp plugins on this host.
  ompPluginInstall = name: spec: ''
    if ! omp plugin list --json 2>/dev/null | grep -q '"name": "${name}"'; then
      $DRY_RUN_CMD omp plugin install ${spec} \
        || echo "ompPlugins: ${name} install failed; rerun: omp plugin install ${spec}" >&2
    fi
  '';
in
{
  home.activation.ompPlugins = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    export PATH=${
      lib.makeBinPath [
        config.home.path
        pkgs.nodejs_24
        pkgs.bun
        pkgs.gcc
        pkgs.gnumake
        pkgs.python3
        pkgs.gnugrep
        pkgs.coreutils
        pkgs.git
      ]
    }:$PATH
    ${ompPluginInstall "omp-stretch" "github:materemias/omp-stretch"}
    ${ompPluginInstall "@horizonloop/omp-cache-meter" "@horizonloop/omp-cache-meter"}
    ${ompPluginInstall "tern-omp-bridge" "github:theblazehen/tern-omp-bridge"}
  '';
}
