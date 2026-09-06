{
  lib,
  stdenv,
  fetchurl,
}:
let
  version = "0.1.30";
in
stdenv.mkDerivation {
  pname = "agentdiff";
  inherit version;

  src = fetchurl {
    url = "https://github.com/codeprakhar25/agentdiff/releases/download/v${version}/agentdiff-v${version}-x86_64-unknown-linux-gnu.tar.gz";
    hash = "sha256-19nMpQQ5kD5lCJ9+ZMBzerS8kNRRUsKKlLe6sDUounM=";
  };

  dontBuild = true;
  dontConfigure = true;
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    tar xzf "$src"
    install -Dm755 agentdiff "$out/bin/agentdiff"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Git-native AI code provenance — records which AI agent wrote which line, signed with ed25519";
    homepage = "https://github.com/codeprakhar25/agentdiff";
    license = [
      licenses.mit
      licenses.asl20
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "agentdiff";
  };
}
