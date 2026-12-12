{
  lib,
  stdenvNoCC,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  zlib,
  tpm2-tss,
  systemd,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  cmake,
  perl,
  openssl,
  git,
  libgit2,
}:
let
  version = "0.19.0";
  pname = "passless";
  meta = with lib; {
    description = "FIDO2 security token emulator";
    homepage = "https://github.com/pando85/passless";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "passless";
  };

  # Prebuilt release avoids a local Rust compile on the common (stellar x86_64)
  # rebuild path. Source fallback kept for non-x86_64-linux.
  prebuilt = stdenvNoCC.mkDerivation {
    inherit pname version meta;
    src = fetchurl {
      url = "https://github.com/pando85/passless/releases/download/v${version}/passless-${version}-x86_64-unknown-linux-gnu.tar.gz";
      hash = "sha256-gKgAkh5pbIXQh5ZOfKscCaJM2JtBfJSc+LfS03YMuUw=";
    };

    sourceRoot = ".";
    nativeBuildInputs = [ autoPatchelfHook ];
    buildInputs = [
      zlib
      tpm2-tss
      systemd
      stdenv.cc.cc.lib
    ];

    installPhase = ''
      runHook preInstall
      install -Dm755 passless $out/bin/passless
      runHook postInstall
    '';
  };

  source = rustPlatform.buildRustPackage {
    inherit pname version meta;
    src = fetchFromGitHub {
      owner = "pando85";
      repo = "passless";
      rev = "v${version}";
      hash = "sha256-SJb+AEAlBLwrmDs8KzUSxbvRQR/oV1uFVbNECa2w8E8=";
    };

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
  };
in
if stdenvNoCC.hostPlatform.isx86_64 && stdenvNoCC.hostPlatform.isLinux then prebuilt else source
