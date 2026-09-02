# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
pkgs: {
  # libfprint-2-tod1-synatudor = pkgs.callPackage ./libfprint-2-tod1-synatudor { };
  synatudor = pkgs.callPackage ./synatudor { };
  oplire = pkgs.callPackage ./oplire { };
  aoe = pkgs.callPackage ./aoe { craneLib = pkgs.craneLib; };
  beadstui = pkgs.callPackage ./beadstui { };
  beads-dashboard = pkgs.callPackage ./beads-dashboard { };
  passless = pkgs.callPackage ./passless { };
  deskmat = pkgs.callPackage ./deskmat { };
}
