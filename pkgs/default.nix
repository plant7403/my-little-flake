# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
pkgs: {
  # libfprint-2-tod1-synatudor = pkgs.callPackage ./libfprint-2-tod1-synatudor { };
  synatudor = pkgs.callPackage ./synatudor { };
  nemo-full = pkgs.callPackage ./nemo-full.nix { };

}
