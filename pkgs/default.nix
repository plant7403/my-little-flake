# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
pkgs:
let
  nymvpn = pkgs.callPackage ./nymvpn { };
in
{
  synatudor = pkgs.callPackage ./synatudor { };
  beadstui = pkgs.callPackage ./beadstui { };
  beads-dashboard = pkgs.callPackage ./beads-dashboard { };
  passless = pkgs.callPackage ./passless { };
  deskmat = pkgs.callPackage ./deskmat { };
  inherit (nymvpn)
    nym-vpn-core
    nym-vpn-app
    nym-vpn-desktop
    nym-vpnd-polkit-policy
    ;

  # Kept agent UX (slim-the-build 2026-10-01)
  skillreaper = pkgs.callPackage ./skillreaper.nix { };
  tmuxlet = pkgs.callPackage ./tmuxlet.nix { };
  agentty = pkgs.callPackage ./agentty.nix { };
  contextzip = pkgs.callPackage ./contextzip.nix { };

  # -- herdr + data pkgs (c0p) --
  herdr = pkgs.callPackage ./herdr.nix { };
  pi-mem = pkgs.callPackage ./pi-mem.nix { };
  pi-reflect = pkgs.callPackage ./pi-reflect.nix { };

  # -- additional packages --
  agent-manager = pkgs.callPackage ./agent-manager.nix { };
  hermes-agent = pkgs.callPackage ./hermes-agent.nix { };
  nh-eval-profile = pkgs.callPackage ./nh-eval-profile.nix { };
  sops-mcp = pkgs.callPackage ./sops-mcp.nix { };
  bitwig-6 = pkgs.callPackage ./bitwig-6 { };
  noctalia-wallpaperctl = pkgs.callPackage ./noctalia-wallpaperctl.nix { };
  niri-wallpaper-watcher = pkgs.callPackage ./niri-wallpaper-watcher.nix { };
  power-tier-switch = pkgs.callPackage ./power-tier-switch.nix { };
}
# ARCHIVED 2026-10-01 (slim-the-build, owner: unused): aoe (pkgs/aoe
# deleted), showagent, gridbash, wt, tu, schliff, agentdiff, jcode,
# codewhale, hax, dvalincode, hcom, ntm, openharness, zap. Sources stay
# in git history (git log -- pkgs/<name>); re-add one line above to revive.
