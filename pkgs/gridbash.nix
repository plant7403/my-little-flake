{
  lib,
  stdenv,
  fetchzip,
}:
let
  version = "0.2.0";
in
stdenv.mkDerivation {
  pname = "gridbash";
  inherit version;

  src = fetchzip {
    url = "https://github.com/jasonsuhari/gridbash/releases/download/v${version}/gridbash-linux-x64-${version}.tgz";
    hash = "sha256-3cXlu7E56zn9MF/o5ErhjwLHRsdMEL2YOnXHwj2G5Pg=";
  };

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/gridbash "$out/bin/gridbash"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Cross-platform terminal grid for running Codex, Claude, Gemini, and other CLI agents side by side";
    homepage = "https://github.com/jasonsuhari/gridbash";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "gridbash";
  };
}
