{
  lib,
  python313Packages,
  fetchFromGitHub,
  sops,
  age,
  makeWrapper,
}:

python313Packages.buildPythonApplication rec {
  pname = "sops-mcp";
  version = "0.10.1";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "privacyplaybook";
    repo = "sops-mcp";
    rev = "v${version}";
    hash = "sha256-/CGMHUaRNOOo812ujEl7eLMthhdnhA5zmuLJ/DwFn3Y=";
  };

  build-system = [
    python313Packages.hatchling
  ];

  dependencies = [
    python313Packages.mcp_1
    python313Packages.python-multipart
    python313Packages.pyyaml
  ];

  nativeBuildInputs = [
    makeWrapper
  ];

  # Tests require network access and running sops/age services; skip in sandbox.
  doCheck = false;

  postFixup = ''
    wrapProgram $out/bin/sops-mcp \
      --prefix PATH : ${
        lib.makeBinPath [
          sops
          age
        ]
      }
  '';

  meta = {
    description = "MCP server for SOPS-encrypted secrets";
    license = lib.licenses.asl20;
    mainProgram = "sops-mcp";
  };
}
