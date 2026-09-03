{
  lib,
  stdenv,
  fetchzip,
  autoPatchelfHook,
  gcc,
  glibc,
}:
let
  version = "0.7.25";
in
stdenv.mkDerivation {
  pname = "hcom";
  inherit version;

  src = fetchzip {
    url = "https://github.com/aannoo/hcom/releases/download/v${version}/hcom-x86_64-unknown-linux-gnu.tar.gz";
    hash = "sha256-cwQKrCHnomf+qCmtL8GOnDPZat9Uy2rwWOGdEoLG4Nc=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    gcc.cc.lib
    glibc
  ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 hcom "$out/bin/hcom"
    runHook postInstall
  '';

  meta = with lib; {
    description = "CLI that coding agents use to message, watch, and spawn each other across terminals";
    homepage = "https://github.com/aannoo/hcom";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "hcom";
  };
}
