{
  lib,
  stdenv,
  fetchzip,
}:
let
  version = "0.1.7";
in
stdenv.mkDerivation {
  pname = "wt";
  inherit version;

  src = fetchzip {
    url = "https://github.com/sahil87/wt/releases/download/v${version}/wt-linux-amd64.tar.gz";
    hash = "sha256-98JkqGLRnnfUJc2WuCNxhaUJkyyIbyGC1RaBXTLD8XE=";
  };

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 wt "$out/bin/wt"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Git worktree CLI for parallel-edit workflows — sibling layout and shell-integrated navigation";
    homepage = "https://github.com/sahil87/wt";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "wt";
  };
}
