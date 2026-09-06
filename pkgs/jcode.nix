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
  version = "0.81.4";
  src = fetchurl {
    url = "https://github.com/1jehuang/jcode/releases/download/v${version}/jcode-linux-x86_64.tar.gz";
    hash = "sha256-fkGPQ7SXm1DoBRV3ZRhCD402etNX2NWlkPV8cKf1Upw=";
  };
in
stdenv.mkDerivation {
  pname = "jcode";
  inherit version src;

  nativeBuildInputs = [
    autoPatchelfHook
    patchelf
  ];

  buildInputs = [
    openssl
    zlib
  ];

  # The tarball contains a shell wrapper (jcode-linux-x86_64) and the
  # actual binary (jcode-linux-x86_64.bin).  Install the binary and
  # create a clean $out/bin/jcode symlink.
  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    tar xzf $src
    mkdir -p $out/bin

    # Install the actual ELF binary
    install -Dm755 jcode-linux-x86_64.bin $out/bin/jcode

    runHook postInstall
  '';

  # autoPatchelfHook handles RPATH; disable the missing-deps check
  # because the binary is a prebuilt that may reference libs we supply
  # through buildInputs.
  autoPatchelfIgnoreMissingDeps = [ "*" ];

  meta = with lib; {
    description = "AI-powered code editor with sessions, tools, and model routing";
    homepage = "https://github.com/1jehuang/jcode";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "jcode";
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
  };
}
