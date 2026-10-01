{
  lib,
  stdenv,
  fetchzip,
}:
let
  version = "1.31.0";
in
stdenv.mkDerivation {
  pname = "ntm";
  inherit version;

  src = fetchzip {
    url = "https://github.com/Dicklesworthstone/ntm/releases/download/v${version}/ntm_${version}_linux_amd64.tar.gz";
    hash = "sha256-te6SqkJoHpjw1w9fvP+sHxd4uKseXMGb+g2t06Wx4nc=";
    # 1.31.0 tarball is a flat file list (no single root dir)
    stripRoot = false;
  };

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 ntm "$out/bin/ntm"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Named Tmux Manager — orchestrate AI coding agents in tmux sessions";
    homepage = "https://github.com/Dicklesworthstone/ntm";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "ntm";
  };
}
