{
  lib,
  craneLib,
  fetchFromGitHub,
  pkg-config,
  cmake,
  perl,
  openssl,
  zlib,
  tpm2-tss,
  git,
}:
let
  version = "0.19.0";
  src = fetchFromGitHub {
    owner = "pando85";
    repo = "passless";
    rev = "v${version}";
    hash = "sha256-SJb+AEAlBLwrmDs8KzUSxbvRQR/oV1uFVbNECa2w8E8=";
  };
  commonArgs = {
    pname = "passless";
    inherit version src;
    strictDeps = true;
    nativeBuildInputs = [
      pkg-config
      cmake
      perl
      git
    ];
    buildInputs = [
      openssl
      zlib
      tpm2-tss
    ];
    cargoExtraArgs = "--package passless-rs --features tpm,agent";
    # shadow-rs requires git info at build time
    preBuild = ''
      if [ ! -d .git ]; then
        git init -q
        git config user.email "nix@build"
        git config user.name "Nix Build"
        git add -A
        git commit -qm "nix build"
        git tag -f "v${version}"
      fi
    '';
  };
  cargoArtifacts = craneLib.buildDepsOnly commonArgs;
in
craneLib.buildPackage (
  commonArgs
  // {
    inherit cargoArtifacts;
    doCheck = false;
    meta = with lib; {
      description = "FIDO2 security token emulator";
      homepage = "https://github.com/pando85/passless";
      license = licenses.mit;
      platforms = platforms.linux;
      mainProgram = "passless";
    };
  }
)
