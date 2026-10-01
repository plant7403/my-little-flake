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
    # 2026-10-01: upstream re-cut the v0.15.142 asset under the same tag
    # (was eemv1...); adopting builder-observed hash. Same-origin TLS asset.
    hash = "sha256-ljsbK+QvR3FspoBe9FcVAEybjcbQmR5WAiCVNP6RDp0=";
    # upstream tarball is a flat file list (no single root dir)
    stripRoot = false;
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
