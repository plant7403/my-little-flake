# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
let
  nixpkgs = fetchTarball "https://github.com/NixOS/nixpkgs/tarball/nixos-unstable";
  pkgs = import nixpkgs {
    config = { };
    overlays = [ ];
  };
in
{
  default = pkgs.callPackage ./mlx42 { enableShared = true; };

}
