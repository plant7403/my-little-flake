# Installs the pi-knowledge omp plugin idempotently on activation. KBs are NOT
# created here: `knowledge_add` exists only as an agent tool, so bootstrap them
# once from an omp session. Node 24 must match the better-sqlite3 build under
# ~/.omp/plugins (ABI 137); the refresh unit pins the same Node.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  version = "0.13.0";
in
{
  home.activation.ompPiKnowledge = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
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
    if ! omp plugin list --json 2>/dev/null | grep -q '"name": "pi-knowledge"'; then
      $DRY_RUN_CMD omp plugin install npm:pi-knowledge@${version} \
        || echo "ompPiKnowledge: plugin install failed; rerun: omp plugin install npm:pi-knowledge@${version}" >&2
    fi
  '';
}
