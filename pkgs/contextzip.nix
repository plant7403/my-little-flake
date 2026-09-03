{
  lib,
  stdenv,
  fetchurl,
}:
let
  version = "0.2.0";
in
stdenv.mkDerivation {
  pname = "contextzip";
  inherit version;

  src = fetchurl {
    url = "https://github.com/jee599/contextzip/releases/download/v${version}/contextzip-linux-x86_64";
    hash = "sha256-0yaeJrAe/pmbRGoxVlhRJembZoq2Bl9pmjjKHI9flcg=";
  };

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/contextzip"
    runHook postInstall
  '';

  meta = with lib; {
    description = "CLI output compression for AI context windows — 40-97% savings across 102 real-world tests";
    homepage = "https://github.com/jee599/contextzip";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "contextzip";
  };
}
