# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
pkgs:
let
  nymvpn = pkgs.callPackage ./nymvpn { };
in
{
  synatudor = pkgs.callPackage ./synatudor { };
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
  nh-eval-profile = pkgs.callPackage ./nh-eval-profile.nix { };
  sops-mcp = pkgs.callPackage ./sops-mcp.nix { };
  noctalia-wallpaperctl = pkgs.callPackage ./noctalia-wallpaperctl.nix { };
  niri-wallpaper-scroll = pkgs.callPackage ./niri-wallpaper-scroll.nix { };
  power-tier-switch = pkgs.callPackage ./power-tier-switch.nix { };
  oh-my-logo = pkgs.callPackage ./oh-my-logo.nix { };
  free-coding-models = pkgs.callPackage ./free-coding-models.nix { };
  color-banner = pkgs.callPackage ./color-banner.nix { };
  grain = pkgs.callPackage ./grain.nix { };
  firecrab = pkgs.callPackage ./firecrab.nix { };

  # Local fork of themix-gui (~/oomox); replaces nixpkgs' version everywhere.
  oomox = pkgs.callPackage ./oomox { };
  themix-gui = pkgs.callPackage ./oomox { };
}
# ARCHIVED 2026-10-01 (slim-the-build, owner: unused): aoe (pkgs/aoe
# deleted), showagent, gridbash, wt, tu, schliff, agentdiff, jcode,
# codewhale, hax, dvalincode, hcom, ntm, openharness, zap. Sources stay
# in git history (git log -- pkgs/<name>); re-add one line above to revive.
# REMOVED 2026-11-06 (unused, no consumers left): agent-manager,
# hermes-agent, bitwig-6, hellish; same recovery path.
