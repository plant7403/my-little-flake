# Agent Context

## Project Overview
NixOS flake configuration for the `stellar` host. Xonsh is the primary shell.

## Key Files
- `modules/nixos/xonsh.nix` — xonsh module config (custom packages, xonshrc, env vars)
- `flake.nix` — flake entry point
- Rebuild: `sudo nixos-rebuild switch --flake .` (requires FIDO auth)

## Packaging Custom Xontribs from Source

### Problem
Some xontribs (e.g. `xontrib-fzf-completions`) aren't in nixpkgs and must be built from source via `buildPythonPackage`. The upstream `pyproject.toml` may use `setuptools_scm`, dynamic versioning, or missing dependencies that break the Nix build.

### Solution Pattern
Use `postPatch` to replace the entire `pyproject.toml` with a clean version, then add the xonsh entry point.

### Critical Details

1. **Entry point group must be `xonsh.xontribs`** (with an **s**) — not `xonsh.xontrib`. Xonsh 0.24.x uses `importlib.metadata.entry_points(group="xonsh.xontribs")` internally. This is the most common mistake.

2. **The `postPatch` heredoc must use consistent indentation** for Nix's multi-line string (`''`) to strip common whitespace correctly.

3. **TOML uses double quotes only** — single quotes are invalid in TOML string values.

4. **Create an empty `__init__.py`** for the Python package directory if the source only contains `.xsh` files.

5. **Place the package in `programs.xonsh.extraPackages`** (top-level), not `programs.xonsh.package.extraPackages` (the xonsh override). The top-level `extraPackages` adds packages to `PYTHONPATH` via the xonsh wrapper.

### Template (from `modules/nixos/xonsh.nix`)
```nix
(ps.buildPythonPackage {
  name = "xontrib-<name>";
  version = "<version>";
  format = "pyproject";
  src = pkgs.fetchFromGitHub {
    owner = "<owner>";
    repo = "<repo>";
    rev = "<rev>";
    hash = "sha256-...";
  };
  buildInputs = [
    pkgs.python3Packages.setuptools
  ];
  postPatch = ''
    cat > pyproject.toml <<TOML
    [project]
    name = "xontrib-<name>"
    version = "0.0.1"
    description = "..."
    readme = "README.md"
    requires-python = ">=3.8"
    license = { text = "..." }
    keywords = ["shell", "xonsh", "xontrib"]
    authors = [
        { name = "...", email = "..." }
    ]

    [project.urls]
    "Homepage" = "https://github.com/..."

    [tool.setuptools]
    package-data = { "xontrib_<name>" = ["xontrib/*.xsh"] }

    [tool.setuptools.packages.find]
    exclude = ["docs*", "tests*"]

    [project.entry-points."xonsh.xontribs"]
    <name> = "xontrib_<name>"

    [build-system]
    requires = ["setuptools>=43.0.0", "wheel"]
    build-backend = "setuptools.build_meta"
    TOML
    mkdir -p xontrib_<name> && touch xontrib_<name>/__init__.py
  '';
  doCheck = false;
})
```

### Xonshrc Loading
In `programs.xonsh.extraConfig`, load with:
```python
xontrib load <name>
```
(The name matches the entry point name, e.g. `fzf_completions`.)

### How Xonsh Discovers Xontribs (0.24.x)
1. Scans `xontrib` namespace package directory for `.py`/`.xsh` files
2. Queries `importlib.metadata.entry_points(group="xonsh.xontribs")`
3. Both methods are merged; either works

### Reference
The working implementation is in `modules/nixos/xonsh.nix` lines ~174-220 (the `xontrib-fzf-completions` build).
