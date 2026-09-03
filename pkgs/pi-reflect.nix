{
  lib,
  stdenv,
  fetchFromGitHub,
}:
stdenv.mkDerivation {
  pname = "pi-reflect";
  version = "unstable-2026-07-21";
  dontBuild = true;
  dontConfigure = true;
  dontCheck = true;

  src = fetchFromGitHub {
    owner = "jo-inc";
    repo = "pi-reflect";
    rev = "33a72886c8d5882b8b89a4a0ace1bb8d35403ef2";
    hash = "sha256-BtDigzxfwinleVSP/GFItcdeLaDixKTyB/txhjs90iI=";
  };

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/pi-reflect"
    cp -r . "$out/share/pi-reflect/"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Self-improving behavioral files for AI coding agents — data-only skill package for herdr";
    homepage = "https://github.com/jo-inc/pi-reflect";
    license = licenses.mit;
    platforms = platforms.all;
  };
}
