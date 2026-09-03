{
  lib,
  stdenv,
  fetchFromGitHub,
}:
stdenv.mkDerivation {
  pname = "pi-mem";
  version = "unstable-2026-07-21";
  dontBuild = true;
  dontConfigure = true;
  dontCheck = true;

  src = fetchFromGitHub {
    owner = "jo-inc";
    repo = "pi-mem";
    rev = "ffb706b8805d64e04919ceff4c82084a67504e5d";
    hash = "sha256-Oa/+BfXFdArylDYB0Z/mPqv799n7nYguFbmKnCp1ac4=";
  };

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/pi-mem"
    cp -r . "$out/share/pi-mem/"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Plain-Markdown persistent memory for AI coding agents — data-only skill package for herdr";
    homepage = "https://github.com/jo-inc/pi-mem";
    license = licenses.mit;
    platforms = platforms.all;
  };
}
