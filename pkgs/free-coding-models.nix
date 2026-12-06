{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage rec {
  pname = "free-coding-models";
  version = "0.6.2";

  src = fetchFromGitHub {
    owner = "vava-nessa";
    repo = "free-coding-models";
    rev = "v${version}";
    hash = "sha256-VvpnVTpWEHmNLFeOvyMKdWqyJjN1PYQUWYc2FF22psU=";
  };

  # 0.6.2 package.json drifted from the shipped 0.5.98 lockfile; npm ci is
  # offline here, so pin the manifest to exactly what the lockfile caches.
  npmDepsFetcherVersion = 2;
  npmDepsHash = "sha256-idXw/5epHv3X/lN6U0vGX3m6WK8Gwv/FpL0EQw2jEVM=";
  npmFlags = [ "--legacy-peer-deps" ];
  # npm pack (in npmInstallHook) triggers prepack -> build:web (needs ImageMagick
  # and dev deps); the shipped tarball already contains the built dashboard.
  npmPackFlags = [ "--ignore-scripts" ];
  dontNpmBuild = true;
  postPatch = ''
    substituteInPlace package.json \
      --replace-fail '"@tanstack/react-table": "^9.2.4"' '"@tanstack/react-table": "^8.21.3"' \
      --replace-fail '"@tanstack/react-virtual": "^3.14.2"' '"kandown": "^0.4.0"'
    sed -i '/"devDependencies": {/,/^  },$/d' package.json
  '';

  meta = {
    description = "Find the fastest coding LLM models in seconds — ping free models from multiple providers, pick the best one for OpenCode, Cursor, or any AI coding assistant";
    homepage = "https://github.com/vava-nessa/free-coding-models";
    license = lib.licenses.mit;
    mainProgram = "free-coding-models";
  };
}
