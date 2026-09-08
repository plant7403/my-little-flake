{
  lib,
  python313Packages,
  fetchFromGitHub,
  fetchurl,
  autoPatchelfHook,
}:
let
  # firecrawl-anydoc 0.2.4 ships wheels only (no sdist on PyPI) and is
  # absent from nixpkgs. The wheel is cp310-abi3 (forward-compatible with
  # 3.13), manylinux x86_64, with ZERO runtime Requires-Dist (verified
  # from wheel METADATA), so vendoring it is trivial and safe.
  firecrawl-anydoc = python313Packages.buildPythonPackage rec {
    pname = "firecrawl-anydoc";
    version = "0.2.4";
    format = "wheel";
    src = fetchurl {
      url = "https://files.pythonhosted.org/packages/fc/16/feeca9705bfdb237f1cb69ede0b373b144c0d51df4297e595a74b815557e/firecrawl_anydoc-0.2.4-cp310-abi3-manylinux_2_17_x86_64.manylinux2014_x86_64.whl";
      hash = "sha256-DlrtAb9tTlxYjTNjiIKT8s7rn+sARJoy4LqZN5fPC9M=";
    };
    nativeBuildInputs = [ autoPatchelfHook ];
    doCheck = false;
    pythonImportsCheck = [ "anydoc" ];
    meta = with lib; {
      description = "Document-to-Markdown extraction backend used by hermes read_file";
      homepage = "https://github.com/NousResearch/hermes-agent";
      license = licenses.mit;
      platforms = [ "x86_64-linux" ];
    };
  };
in
python313Packages.buildPythonApplication rec {
  pname = "hermes-agent";
  # Upstream release "Hermes Agent v0.21.1 (v2026.9.7)": the version lives
  # in pyproject.toml while git tags use the calendar form, so pin the tag.
  version = "0.21.1";
  src = fetchFromGitHub {
    owner = "NousResearch";
    repo = "hermes-agent";
    rev = "v2026.9.7";
    hash = "sha256-2NuDx7rjsoBDO4I/iMoZsJ+5IaAbiNrDc+sFuzOe08w=";
  };
  format = "pyproject";

  # Upstream setup.py refuses wheel/sdist builds unless this is set
  # (their uv2nix derivation nix/python.nix sets it; snip mirroring here
  # for the nixpkgs-deps build).
  env.HERMES_NIX_BUILD = "1";
  nativeBuildInputs = with python313Packages; [
    setuptools
    wheel
  ];
  # Core deps from pyproject [project].dependencies; exact == pins relaxed
  # via pythonRelaxDeps (nixpkgs versions verified 2026-09-08, most match
  # exactly). Extras materialised: httpx[socks] -> socksio, PyJWT[crypto]
  # -> cryptography, uvicorn[standard] -> uvloop httptools watchfiles.
  # OMITTED: nemo-relay (nixpkgs 0.7.3 vs pin >=0.8.3,<0.9; upstream treats
  # absence as the no-op-Relay-host fallback) and win32-marked deps.
  propagatedBuildInputs = with python313Packages; [
    openai
    certifi
    python-dotenv
    fire
    httpx
    socksio
    rich
    tenacity
    pyyaml
    ruamel-yaml
    requests
    jinja2
    firecrawl-anydoc
    pydantic
    prompt-toolkit
    croniter
    snowballstemmer
    packaging
    markdown
    pyjwt
    urllib3
    cryptography
    psutil
    websockets
    pathspec
    fastapi
    uvicorn
    uvloop
    httptools
    watchfiles
    python-multipart
    ptyprocess
    pillow
    anthropic
  ];
  pythonRelaxDeps = true;
  # nemo-relay omitted (see dep comment above); snip strip the requirement
  # so the runtime-deps hook does not demand it.
  pythonRemoveDeps = [ "nemo-relay" ];
  doCheck = false;
  pythonImportsCheck = [ "hermes_cli" ];
  meta = with lib; {
    description = "Hermes Agent by Nous Research - self-improving AI coding agent CLI";
    homepage = "https://github.com/NousResearch/hermes-agent";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "hermes";
  };
}
