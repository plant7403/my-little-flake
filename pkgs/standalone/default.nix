# default.nix
let
  nixpkgs = fetchGit "https://github.com/NixOS/nixpkgs.git";
  pkgs = import nixpkgs {
    config = { };
    overlays = [ ];
  };
in
{
  hello = pkgs.callPackage ./bitwig.nix { };
}
