{
  lib,
  stdenv,
  fetchzip,
}:
let
  version = "0.35.0";
in
stdenv.mkDerivation {
  pname = "agent-manager";
  inherit version;

  src = fetchzip {
    url = "https://github.com/YoanWai/agent-manager/releases/download/v${version}/agent-manager_${version}_linux_amd64.tar.gz";
    hash = "sha256-wsv3bY2yWkXregx+hT3v21T44B6huevh8LV8fvT0etY=";
    # upstream tarball is a flat file list (no single root dir)
    stripRoot = false;
  };

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 agent-manager "$out/bin/agent-manager"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Terminal UI to manage AI coding-agent sessions (Claude Code, OpenCode, Codex, Grok, Gemini CLI) in tmux";
    homepage = "https://github.com/YoanWai/agent-manager";
    license = licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "agent-manager";
  };
}
