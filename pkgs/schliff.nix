{
  lib,
  python3,
}:
python3.pkgs.buildPythonApplication {
  pname = "schliff";
  version = "8.11.1";
  format = "pyproject";

  src = python3.pkgs.fetchPypi {
    pname = "schliff";
    version = "8.11.1";
    hash = "sha256-4wu4LkJy4iLUn6HyLncELY8mLsxcw5oWsLMofz/CX+w=";
  };

  nativeBuildInputs = [
    python3.pkgs.setuptools
    python3.pkgs.wheel
  ];

  pythonRelaxDeps = true;

  doCheck = false;

  meta = with lib; {
    description = "The Ruff for AGENTS.md — deterministic quality scores for the instruction files that drive your AI";
    homepage = "https://github.com/Zandereins/schliff";
    license = licenses.mit;
    platforms = platforms.unix;
    mainProgram = "schliff";
  };
}
