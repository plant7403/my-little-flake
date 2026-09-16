# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
pkgs:
let
  nymvpn = pkgs.callPackage ./nymvpn { };
in
{
  # libfprint-2-tod1-synatudor = pkgs.callPackage ./libfprint-2-tod1-synatudor { };
  synatudor = pkgs.callPackage ./synatudor { };
  oplire = pkgs.callPackage ./oplire { };
  aoe = pkgs.callPackage ./aoe { craneLib = pkgs.craneLib; };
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

  # -- T0 prebuilt trio (3bw) --
  skillreaper = pkgs.callPackage ./skillreaper.nix { };
  showagent = pkgs.callPackage ./showagent.nix { };
  tmuxlet = pkgs.callPackage ./tmuxlet.nix { };

  # -- T1a fleet (1od) --
  agentty = pkgs.callPackage ./agentty.nix { };
  gridbash = pkgs.callPackage ./gridbash.nix { };
  wt = pkgs.callPackage ./wt.nix { };
  tu = pkgs.callPackage ./tu.nix { };
  contextzip = pkgs.callPackage ./contextzip.nix { };
  schliff = pkgs.callPackage ./schliff.nix { };
  agentdiff = pkgs.callPackage ./agentdiff.nix { };

  # -- T2 heavy UX (buj) --
  jcode = pkgs.callPackage ./jcode.nix { };
  codewhale = pkgs.callPackage ./codewhale.nix { };
  hax = pkgs.callPackage ./hax.nix { };

  # -- herdr + data pkgs (c0p) --
  herdr = pkgs.callPackage ./herdr.nix { };
  pi-mem = pkgs.callPackage ./pi-mem.nix { };
  pi-reflect = pkgs.callPackage ./pi-reflect.nix { };

  # -- additional packages --
  agent-manager = pkgs.callPackage ./agent-manager.nix { };
  hermes-agent = pkgs.callPackage ./hermes-agent.nix { };
  dvalincode = pkgs.callPackage ./dvalincode.nix { };
  hcom = pkgs.callPackage ./hcom.nix { };
  nh-eval-profile = pkgs.callPackage ./nh-eval-profile.nix { };
  ntm = pkgs.callPackage ./ntm.nix { };
  openharness = pkgs.callPackage ./openharness.nix { };
  zap = pkgs.callPackage ./zap.nix { };
  sops-mcp = pkgs.callPackage ./sops-mcp.nix { };
  bitwig-6 = pkgs.callPackage ./bitwig-6 { };
  noctalia-wallpaperctl = pkgs.callPackage ./noctalia-wallpaperctl.nix { };
  power-tier-switch = pkgs.callPackage ./power-tier-switch.nix { };
}
