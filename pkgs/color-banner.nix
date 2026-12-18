{
  lib,
  python3Packages,
}:
python3Packages.buildPythonApplication rec {
  pname = "color-banner";
  version = "0.5.2";
  pyproject = true;

  src = python3Packages.fetchPypi {
    pname = "color_banner";
    inherit version;
    hash = "sha256-+xOA+0ISFU3Y8mDjyCEGh3J0eedlDIPnRmxJxRLgMnA=";
  };

  build-system = [ python3Packages.hatchling ];
  dependencies = [ python3Packages.pyfiglet ];

  # Upstream pins hatchling<1.25; nixpkgs' is newer and builds this fine.
  postPatch = ''
    substituteInPlace pyproject.toml --replace-fail 'hatchling<1.25' 'hatchling'
  '';

  meta = {
    description = "Colorful 24-bit figlet ASCII banners with gradient palettes";
    homepage = "https://github.com/EntropyWorks/color-banner";
    license = lib.licenses.asl20;
    mainProgram = "color-banner";
  };
}
