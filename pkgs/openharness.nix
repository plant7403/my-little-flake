{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage {
  pname = "openharness";
  version = "2.39.0";

  src = fetchFromGitHub {
    owner = "zhijiewong";
    repo = "openharness";
    rev = "v2.39.0";
    hash = "sha256-redzgNPQnqZnwN0sE2m+e4MpCpesKU/2En7yk24y3Q4=";
  };

  npmDepsHash = "sha256-ah2A+XTdT91m1A3bKgUqMtDCKdYFStKLycJXsSnukVA=";

  buildPhase = ''
    runHook preBuild
    npm run build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin"
    cp dist/main.js "$out/bin/oh"
    chmod 755 "$out/bin/oh"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Open source local terminal coding agent that works with any LLM";
    homepage = "https://github.com/zhijiewong/openharness";
    license = licenses.mit;
    platforms = platforms.unix;
    mainProgram = "oh";
  };
}
