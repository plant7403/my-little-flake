{
  lib,
  stdenv,
  fetchurl,
}:
let
  version = "0.6.0";
in
stdenv.mkDerivation {
  pname = "agentty";
  inherit version;

  src = fetchurl {
    url = "https://github.com/1ay1/agentty/releases/download/v${version}/agentty-linux-x86_64";
    hash = "sha256-osJxNqNJI6Ztop9hWny30HMx+78UTCLOdcejvxDt2Pk=";
  };

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/agentty"
    runHook postInstall
  '';

  meta = with lib; {
    description = "AI pair programming in your terminal — one static binary, sub-ms startup, any model";
    homepage = "https://github.com/1ay1/agentty";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "agentty";
  };
}
