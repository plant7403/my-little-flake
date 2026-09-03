{
  lib,
  stdenv,
  fetchzip,
}:
let
  version = "0.4.0";
in
stdenv.mkDerivation {
  pname = "hax";
  inherit version;

  src = fetchzip {
    url = "https://github.com/OleksandrChekhovskyi/hax/releases/download/v${version}/hax-${version}-linux-x86_64.tar.gz";
    hash = "sha256-GnkNCmqTE6U9fxVLMpxYRP8IyW+iGL6UfZZsf5l2TKA=";
  };

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 hax "$out/bin/hax"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Minimalist, terminal-native coding agent written in C";
    homepage = "https://github.com/OleksandrChekhovskyi/hax";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "hax";
  };
}
