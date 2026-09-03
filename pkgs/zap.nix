{
  lib,
  stdenv,
  fetchzip,
  autoPatchelfHook,
  openssl,
  gcc,
  glibc,
}:
let
  version = "0.15.142";
in
stdenv.mkDerivation {
  pname = "zap";
  inherit version;

  src = fetchzip {
    url = "https://github.com/zap-coding-agent/zap-coding-agent/releases/download/v${version}/zap-linux-x86_64.tar.gz";
    hash = "sha256-eemv1+9g+J5zw5FmGXowwb0raxu4ln2sHppsFT9wvRY=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [
    openssl
    gcc.cc.lib
    glibc
  ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 zap "$out/bin/zap"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Skill-first AI coding agent in Rust — injects only the context your task needs";
    homepage = "https://github.com/zap-coding-agent/zap-coding-agent";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "zap";
  };
}
