{
  lib,
  stdenv,
  fetchurl,
}:
stdenv.mkDerivation rec {
  pname = "skillreaper";
  version = "0.8.0";

  src = fetchurl {
    url = "https://github.com/thousandflowers/skillreaper/releases/download/v${version}/skillreaper_linux_amd64.tar.gz";
    hash = "sha256-DN/dDonesHJ2mAh3spSeIoVswbvzFV3cn+JW/Z2HIYY=";
  };

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    tar xzf $src
    install -Dm755 skillreaper $out/bin/skillreaper
    runHook postInstall
  '';

  meta = with lib; {
    description = "Measure and prune dead weight in AI agent context windows";
    homepage = "https://github.com/thousandflowers/skillreaper";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "skillreaper";
  };
}
