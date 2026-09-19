{
  lib,
  python3,
  fetchFromGitHub,
}:
python3.pkgs.buildPythonApplication rec {
  pname = "beads-dashboard";
  ver = "0.2.0";
  version = ver;

  src = fetchFromGitHub {
    owner = "ntellis";
    repo = "beads-dashboard";
    rev = "main";
    hash = "sha256-dJ82FLEPlMv0yg1LsorWNUMNbl26Nee/WzqExvxUTvw=";
  };

  patches = [
    ./bd-compat.patch
    ./bd-perf.patch
  ];

  pyproject = true;

  build-system = [
    python3.pkgs.setuptools
    python3.pkgs.setuptools-scm
  ];

  dependencies = [
    python3.pkgs.websockets
  ];

  doCheck = false;

  meta = with lib; {
    description = "Visual dashboard for the beads issue tracker";
    homepage = "https://github.com/ntellis/beads-dashboard";
    license = licenses.mit;
    mainProgram = "beads-dashboard";
    platforms = platforms.linux;
  };
}
