# Installs the pi-knowledge omp plugin idempotently on activation. KBs are NOT
# created here: `knowledge_add` exists only as an agent tool, so bootstrap them
# once from an omp session. Runtime env (auto-inject, watch, Node 22) is pinned
# in the omp wrapper in programs.nix.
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
        pkgs.nodejs_22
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
