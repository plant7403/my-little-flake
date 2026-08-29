{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchurl,
  meson,
  ninja,
  pkg-config,
  innoextract,
  findutils,
  openssl,
  libusb1,
  libcap,
  libseccomp,
  glib,
  dbus,
  libfprint-tod,
  systemdMinimal,
  gusb,
  json-glib,
  pkgs,
  gcc,
  libc,
  glibc,
  readline,
  git,
}:
stdenv.mkDerivation {
  pname = "hellish";
  version = "1.0.0";

  src = fetchFromGitHub {
    owner = "Univers42";
    repo = "hellish";
    rev = "59d299ed120ee6c57582f55ef54dd3a01133d28c";
    hash = "sha256-+T/4/HTxO08dIP6M7iSHPE2WKVFzeE2yfGlGwwB/yzE=";
    fetchSubmodules = true;
  };
  enableParallelBuilding = true;
  # makeFlags = [
  #   #"PREFIX=$(out)"
  #   "OPT=1"
  # ];
  # unpackPhase = ''
  #   cd $src
  #   ls -la
  #   pwd
  # '';
  buildTarget = "hellish";
  # setSourceRoot = "sourceRoot=$(echo */my-sub-directory)";
  # buildPhase = ''
  #   runHook preBuild
  #    make
  #   runHook postBuild
  # '';
  doCheck = false;
  checkTarget = "test";

  installTargets = "user-install";
  # install
  # installPhase = ''
  #   runHook preInstall
  #   mkdir -p $out
  #   cp build/bin $out -r
  #   runHook postInstall
  # '';
  nativeBuildInputs = [
    # pkg-config
    # gcc
    # libc
    # glibc
    # readline
    git
  ];

  buildInputs = [
    # openssl
    # libusb1
    # libcap
    # libseccomp
    # glib
    # dbus
    # libfprint-tod
    # systemdMinimal
    # gusb
    # json-glib
    readline
  ];

  meta = with lib; {
    description = "Hellish";
    homepage = "https://github.com/Univers42/hellish";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
  };
}
