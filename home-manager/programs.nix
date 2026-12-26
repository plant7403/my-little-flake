{ pkgs, lib, ... }:
let
  ompSkillFind = pkgs.writeShellScriptBin "omp-skill-find" ''
    # Search internet skills (skills.sh ecosystem). Installs nothing.
    # Usage: omp-skill-find <query>
    exec ${pkgs.bun}/bin/bunx skills@latest find "$@"
  '';
  ompSkillAdd = pkgs.writeShellScriptBin "omp-skill-add" ''
    # Install a skill from skills.sh into ~/.agents/skills (omp reads it).
    # Usage: omp-skill-add <owner/repo[@skill]> [-g] [--agent ...]
    set -euo pipefail
    if [ $# -eq 0 ]; then
      echo "usage: omp-skill-add <owner/repo[@skill]> [-g] [--agent <name>]" >&2
      echo "example: omp-skill-add vercel-labs/agent-skills@vercel-react-best-practices -g -y" >&2
      exit 2
    fi
    exec ${pkgs.bun}/bin/bunx skills@latest add "$@"
  '';
  ompPluginSearch = pkgs.writeShellScriptBin "omp-plugin-search" ''
    # Search npm for omp/oh-my-pi plugins (internet marketplace/discovery).
    # Usage: omp-plugin-search [query]
    set -euo pipefail
    q="''${1:-omp-plugin}"
    size="''${2:-20}"
    ${pkgs.curl}/bin/curl -fsSLG "https://registry.npmjs.org/-/v1/search" \
      --data-urlencode "text=$q keywords:omp-plugin,oh-my-pi,pi-package" \
      --data-urlencode "size=$size" \
    | ${pkgs.jq}/bin/jq -r '
      .objects[]?.package
      | [.name, .version, (.description // "" | gsub("\\n"; " ") | .[0:90])]
      | @tsv
    ' | ${pkgs.gawk}/bin/awk -F"\t" '{printf "%-42s %-10s %s\n  install: omp plugin install npm:%s\n", $1,$2,$3,$1}'
  '';
  ompPluginAdd = pkgs.writeShellScriptBin "omp-plugin-add" ''
    # Install an omp plugin from npm. Usage: omp-plugin-add <pkg> [--local]
    # Example: omp-plugin-add @mcuste/pi-diagram
    set -euo pipefail
    if [ $# -eq 0 ]; then
      echo "usage: omp-plugin-add <npm-pkg> [--local]" >&2
      echo "example: omp-plugin-add @mcuste/pi-diagram" >&2
      exit 2
    fi
    arg="$1"; shift
    case "$arg" in
      npm:*) ;;
      *) arg="npm:$arg" ;;
    esac
    exec omp plugin install "$arg" "$@"
  '';
in
{
  home.packages = with pkgs; [
    mcp-nixos
    dnsutils
    oomox
    oh-my-logo
    free-coding-models
    (lib.hiPrio oh-my-pi)

    color-banner
    ompSkillFind
    ompSkillAdd
    ompPluginSearch
    ompPluginAdd

    nixfmt
    nil
    nixd
    thunderbird-cli

    playerctl
    gst

    usbguard-notifier
    jdk25_headless

    nym

    grayjay

    qbittorrent
    # opencode-benchmark-dashboard runtime + SOPS/age MCP server
    bun
    sops-mcp

    deskmat
    nix-converter
    sirikali
    nurl
    smartmontools # smartd monitors /dev/nvme0n1
    bat
    lsd
    delta
    duf
    fd
    ripgrep
    jq
    tldr
    gtop
    gping
    procs
    psmisc # fuser, killall, pstree
    htop
  ];
}
