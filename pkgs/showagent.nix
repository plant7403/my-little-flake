{
  lib,
  stdenv,
  fetchurl,
}:
stdenv.mkDerivation rec {
  pname = "showagent";
  version = "0.11.2";

  src = fetchurl {
    url = "https://github.com/aytzey/showagent/releases/download/v${version}/showagent_v${version}_linux_amd64";
    hash = "sha256-XSjXtCSoPBenl6IFGvD4KgxMfNOP1Wt7GXEjNziN+9I=";
  };

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/showagent
    runHook postInstall
  '';

  meta = with lib; {
    description = "Cross-agent session manager - resume, convert, and browse coding sessions across Claude, Codex, Gemini, OpenCode, and more";
    homepage = "https://github.com/aytzey/showagent";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "showagent";
  };
}
