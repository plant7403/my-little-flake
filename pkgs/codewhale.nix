{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  patchelf,
  # runtime deps
  openssl,
  zlib,
}:
let
  version = "0.9.11";
  src = fetchurl {
    url = "https://github.com/Hmbown/CodeWhale/releases/download/v${version}/codewhale-linux-x64.tar.gz";
    hash = "sha256-QPY4P5mfvja+XRUtZgz+KmmpszCf8RQb/YA1AFpHEL8=";
  };
in
stdenv.mkDerivation {
  pname = "codewhale";
  inherit version src;

  nativeBuildInputs = [
    autoPatchelfHook
    patchelf
  ];

  buildInputs = [
    openssl
    zlib
  ];

  # The tarball contains codewhale, codew, and install.sh
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin

    install -Dm755 codewhale $out/bin/codewhale
    install -Dm755 codew $out/bin/codew

    runHook postInstall
  '';

  autoPatchelfIgnoreMissingDeps = [ "*" ];

  meta = with lib; {
    description = "AI-powered code editor with sessions, tools, and model routing (CodeWhale)";
    homepage = "https://github.com/Hmbown/CodeWhale";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "codewhale";
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
  };
}
