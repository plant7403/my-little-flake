{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage {
  pname = "tu";
  version = "0.11.5";

  src = fetchFromGitHub {
    owner = "sahil87";
    repo = "tu";
    rev = "v0.11.5";
    hash = "sha256-VWFvC6aTg34khLkurT7g7vsXTnD/g0EP3UmnB6dvCto=";
  };

  npmDepsHash = "sha256-9XILpzWu6LUpI7AnFV/hOEYhiWNcbaW/c/vY3aP6hcQ=";

  postPatch = ''
    patchShebangs scripts/build.sh
  '';

  buildPhase = ''
    runHook preBuild
    npm run build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin"
    cp dist/tu.mjs "$out/bin/tu"
    chmod 755 "$out/bin/tu"
    runHook postInstall
  '';

  meta = with lib; {
    description = "AI coding assistant cost tracking CLI — track token usage across Claude Code, Codex, OpenCode";
    homepage = "https://github.com/sahil87/tu";
    license = licenses.mit;
    platforms = platforms.unix;
    mainProgram = "tu";
  };
}
