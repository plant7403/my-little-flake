{
  lib,
  stdenv,
  bc,
  findutils,
  gdk-pixbuf,
  glib,
  gnugrep,
  gnumake,
  gnused,
  gobject-introspection,
  gtk3,
  imagemagick,
  librsvg,
  optipng,
  python3,
  sassc,
  util-linux,
  wrapGAppsHook3,
  zip,
}:
let
  py = python3.withPackages (p: [
    p.pygobject3
    # Optional upstream deps (image import / base16 export); included so the
    # vendored fork's plugins work out of the box.
    p.pillow
    p.pystache
    p.pyyaml
  ]);
in
stdenv.mkDerivation {
  pname = "oomox";
  version = "1.15.1-unstable-fork";

  # Vendored from ~/oomox (actionless/themix-gui fork, local edits + the
  # initialised base16/export_oomoxify/theme_oomox plugin trees). Icon/GTK
  # theme plugins whose upstream theme submodules were never initialised are
  # intentionally omitted.
  src = ./src;

  nativeBuildInputs = [
    gobject-introspection
    py
    sassc
    wrapGAppsHook3
  ];

  buildInputs = [
    gdk-pixbuf
    glib
    gtk3
    librsvg
    py
  ];

  postPatch = ''
    patchShebangs --build .
    substituteInPlace gui.sh packaging/bin/{oomox-gui,themix-gui,themix-multi-export} \
      --replace-fail python3 ${lib.getExe py}
    if [ -f plugins/base16/packaging/bin/themix-base16-cli ]; then
      substituteInPlace plugins/base16/packaging/bin/themix-base16-cli \
        --replace-fail python3 ${lib.getExe py}
    fi
  '';

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    make DESTDIR=/ APPDIR=$out/opt/oomox PREFIX=$out \
      install_gui \
      install_import_images \
      install_import_xresources \
      install_export_xresources \
      install_import_stylix \
      install_export_stylix \
      install_theme_oomox \
      install_plugin_base16 \
      install_export_oomoxify

    python -O -m compileall $out/opt/oomox/oomox_gui -d /opt/oomox/oomox_gui

    # Runtime tools used by theme/icon export scripts.
    gappsWrapperArgs+=(--prefix PATH : ${
      lib.makeBinPath [
        bc
        findutils
        glib
        gnugrep
        gnumake
        gnused
        gtk3
        imagemagick
        optipng
        sassc
        util-linux
        zip
      ]
    })

    runHook postInstall
  '';

  meta = {
    description = "Graphical application for designing themes and exporting them using plugins (local fork)";
    homepage = "https://github.com/themix-project/themix-gui";
    license = lib.licenses.gpl3Only;
    mainProgram = "themix-gui";
    platforms = lib.platforms.linux;
  };
}
