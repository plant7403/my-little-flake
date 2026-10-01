{
  lib,
  fetchFromGitHub,
  python3,
  wrapGAppsHook4,
  gtk4,
  gtk4-layer-shell,
  gobject-introspection,
  python3Packages,
  tealdeer,
}:
let
  runtimeDeps = [ tealdeer ];
in
python3.pkgs.buildPythonApplication {
  pname = "deskmat";
  version = "unstable-2025-08-28";
  format = "other";

  src = fetchFromGitHub {
    owner = "NicoSenerman";
    repo = "deskmat";
    rev = "20b13ad93cecb90579240a96e483d8cae516f795";
    hash = "sha256-SWBpkP/XrzXGilz6+6SnQ+TibccBxaMnnXmowH6b3cU=";
  };

  nativeBuildInputs = [
    wrapGAppsHook4
    gobject-introspection
  ];

  buildInputs = [
    gtk4
    gtk4-layer-shell
  ];

  propagatedBuildInputs = [
    python3Packages.pygobject3
    python3Packages.pyyaml
  ];

  dontBuild = true;
  dontConfigure = true;

  # Fast --help/--version: answer without importing GTK (~2s saved).
  # See fast-help.py (same dir). Normal launches fall through to `import gi`.
  postPatch = ''
    ${python3.interpreter} ${./fast-help.py} deskmat
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin
    install -Dm755 deskmat $out/bin/deskmat
    runHook postInstall
  '';

  postFixup = ''
    # Wrap with LD_PRELOAD for gtk4-layer-shell (needed so the library
    # loads before GTK4 initializes, otherwise the layer surface silently
    # falls back to a regular window).
    wrapProgram $out/bin/deskmat \
      --prefix LD_PRELOAD : ${lib.getLib gtk4-layer-shell}/lib/libgtk4-layer-shell.so \
      --prefix PATH : ${lib.makeBinPath runtimeDeps}
  '';

  meta = with lib; {
    description = "Wayland cheat sheet overlay — interactive command reference with tldr integration, powered by GTK4 Layer Shell";
    homepage = "https://github.com/NicoSenerman/deskmat";
    license = licenses.mit;
    platforms = platforms.unix;
    mainProgram = "deskmat";
  };
}
