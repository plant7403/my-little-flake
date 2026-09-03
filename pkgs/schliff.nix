{
  lib,
  python3,
}:
python3.pkgs.buildPythonApplication {
  pname = "schliff";
  version = "8.11.1";
  format = "setuptools";

  src = python3.pkgs.fetchPypi {
    pname = "schliff";
    version = "8.11.1";
    hash = "sha256-qV0xF37JWEHVebhvI+FlDNP7Jdey+e830cRHHFA9y08=";
  };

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
