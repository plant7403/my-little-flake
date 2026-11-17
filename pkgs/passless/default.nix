{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  cmake,
  perl,
  openssl,
  zlib,
  tpm2-tss,
  systemd,
  git,
  libgit2,
}:
let
  version = "0.19.0";
  src = fetchFromGitHub {
    owner = "pando85";
    repo = "passless";
    rev = "v${version}";
    hash = "sha256-SJb+AEAlBLwrmDs8KzUSxbvRQR/oV1uFVbNECa2w8E8=";
  };
in
rustPlatform.buildRustPackage {
  pname = "passless";
  inherit version src;

  cargoHash = "sha256-1DNvE975F/CKDh36ymcKjBYcivY6nLZIZ4RsC544110=";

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
    systemd
    # The 2026-11-13 nixpkgs bump sets LIBGIT2_NO_VENDOR=1 in the cargo env, so
    # libgit2-sys aborts instead of vendoring ("no compatible system libgit2
    # could be found"). nixpkgs' own passless 0.20.2 carries the same input.
    libgit2
  ];

  cargoBuildFlags = "--package passless-rs --features tpm,agent";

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

  doCheck = false;

  meta = with lib; {
    description = "FIDO2 security token emulator";
    homepage = "https://github.com/pando85/passless";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "passless";
  };
}
