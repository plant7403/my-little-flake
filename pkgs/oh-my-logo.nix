{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
}:
buildNpmPackage rec {
  pname = "oh-my-logo";
  version = "0.5.0";

  src = fetchFromGitHub {
    owner = "shinshin86";
    repo = "oh-my-logo";
    rev = "v${version}";
    hash = "sha256-Vf2Jl0JvundYEae5STmqeq06gqu2/fVRN6tUXXS5kHQ=";
  };

  npmDepsHash = "sha256-DDbj6HzhRdUmuZV/6yykw3syCCwhnwsfPpSUSrjUoSQ=";

  meta = {
    description = "CLI that renders text as ASCII art with gradient colors";
    homepage = "https://github.com/shinshin86/oh-my-logo";
    license = lib.licenses.mit;
    mainProgram = "oh-my-logo";
  };
}
