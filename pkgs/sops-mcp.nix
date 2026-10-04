{
  lib,
  python3,
  fetchzip,
  sops,
  age,
  age-plugin-yubikey,
  makeWrapper,
}:
python3.pkgs.buildPythonApplication {
  pname = "sops-mcp";
  version = "0.10.1";
  format = "pyproject";
  src = fetchzip {
    url = "https://github.com/privacyplaybook/sops-mcp/archive/refs/tags/v0.10.1.tar.gz";
    hash = "sha256-/CGMHUaRNOOo812ujEl7eLMthhdnhA5zmuLJ/DwFn3Y=";
  };
  nativeBuildInputs = [
    python3.pkgs.hatchling
    makeWrapper
  ];
  propagatedBuildInputs = with python3.pkgs; [
    mcp
    python-multipart
    pyyaml
  ];
  pythonRelaxDeps = true;
  doCheck = false;
  postFixup = ''
    wrapProgram $out/bin/sops-mcp \
      --prefix PATH : ${
        lib.makeBinPath [
          sops
          age
          # q4bd.3: age plugin must resolve inside the agent-facing sops
          # path too, or edits break once the user identity is plugin-backed.
          age-plugin-yubikey
        ]
      }
  '';
  meta = with lib; {
    description = "MCP server for creating and managing SOPS-encrypted secret files using age encryption";
    homepage = "https://github.com/privacyplaybook/sops-mcp";
    license = licenses.asl20;
    platforms = platforms.unix;
    mainProgram = "sops-mcp";
  };
}
