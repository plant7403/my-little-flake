{
  alsa-lib,
  atk,
  autoPatchelfHook,
  bubblewrap,
  cairo,
  dpkg,
  fetchurl,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  harfbuzz,
  lcms,
  lib,
  libglvnd,
  libjack2,
  libjpeg8,
  libnghttp2,
  libudev-zero,
  libx11,
  libxcb,
  libxcb-util,
  libxcb-wm,
  libxcursor,
  libxkbcommon,
  libxtst,
  makeBinaryWrapper,
  pango,
  pipewire,
  requireFile,
  stdenv,
  vulkan-loader,
  wrapGAppsHook3,
  writeShellScript,
  xcb-imdkit,
  zlib,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "bitwig-studio6";
  version = "6.1";

  # Local redistribution-restricted bundle (Team Totoro 6.1 deb + cracked
  # bitwig.jar). Pinned by hash via requireFile, so plain pure
  # `nix build .#bitwig-6` works. One-time setup per machine (the files
  # cannot be fetched): register both blobs in the store with
  #   nix-store --add-fixed sha256 "/home/inti/Downloads/Bitwig Studio 6 v6.1-Team Totoro/Bitwig.Studio.6.v6.1.LiNUX-Team.Totoro/bitwig-studio-6.1.deb"
  #   nix-store --add-fixed sha256 "/home/inti/Downloads/Bitwig Studio 6 v6.1-Team Totoro/Bitwig.Studio.6.v6.1.LiNUX-Team.Totoro/bitwig.jar"
  src = requireFile {
    name = "bitwig-studio-6.1.deb";
    hash = "sha256-dJbwn8JNHuSZ/lKQV4zoSbbthDdHl4J7hhmOZ5AdA2M=";
    message = ''
      Team Totoro bitwig-studio-6.1.deb is missing from the Nix store.
      Register it with:
        nix-store --add-fixed sha256 "/home/inti/Downloads/Bitwig Studio 6 v6.1-Team Totoro/Bitwig.Studio.6.v6.1.LiNUX-Team.Totoro/bitwig-studio-6.1.deb"
    '';
  };
  crack = requireFile {
    name = "bitwig.jar";
    hash = "sha256-D38TcFXGtTz3RSG0gQCc1H1S0NOhdI2dwrD4aIfdkfY=";
    message = ''
      Team Totoro bitwig.jar crack is missing from the Nix store.
      Register it with:
        nix-store --add-fixed sha256 "/home/inti/Downloads/Bitwig Studio 6 v6.1-Team Totoro/Bitwig.Studio.6.v6.1.LiNUX-Team.Totoro/bitwig.jar"
    '';
  };

  strictDeps = true;

  nativeBuildInputs = [
    autoPatchelfHook
    dpkg
    makeBinaryWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    atk
    cairo
    freetype
    gdk-pixbuf
    glib
    gtk3
    harfbuzz
    lcms
    libglvnd
    (lib.getLib stdenv.cc.cc)
    libjack2
    libjpeg8
    libnghttp2
    libudev-zero
    libx11
    libxcb
    libxcb-util
    libxcb-wm
    libxcursor
    libxkbcommon
    libxtst
    pango
    pipewire
    vulkan-loader
    xcb-imdkit
    zlib
    alsa-lib
  ];

  dontWrapGApps = true; # we only want $gappsWrapperArgs here

  installPhase = ''
    runHook preInstall

    mkdir "$out"
    cp -r usr/share "$out"
    cp $crack opt/bitwig-studio/bin/bitwig.jar
    cp -r opt/bitwig-studio "$out"/libexec

    # Bitwig includes a copy of libxcb-imdkit.
    # Removing it will force it to use our version.
    rm "$out"/libexec/lib/bitwig-studio/libxcb-imdkit.so.1

    runHook postInstall
  '';

  postFixup =
    let
      wrapper = writeShellScript "bitwig-studio" ''
        set -e

        currentDir="$(cd "$(dirname "$0")" && pwd)"
        outDir="$(cd "$currentDir/.." && pwd)"

        TMPDIR="$(mktemp --directory)"
        cp -r "$outDir"/libexec/resources/VampTransforms "$TMPDIR"
        chmod -R u+w "$TMPDIR/VampTransforms"

        bwrap \
          --bind / / \
          --bind "$TMPDIR"/VampTransforms "$outDir"/libexec/resources/VampTransforms \
          --dev-bind /dev /dev \
          "$outDir"/libexec/bitwig-studio \
          || true

        rm -rf "$TMPDIR"
      '';
    in
    ''
      for e in "$out"/libexec/bin/*gtk*; do
        if [ -f "$e" ] && [ -x "$e" ]; then
          wrapProgram "$e" "''${gappsWrapperArgs[@]}"
        fi
      done

      install -D ${wrapper} "$out"/bin/bitwig-studio
      wrapProgram "$out"/bin/bitwig-studio \
        --prefix PATH : ${lib.makeBinPath [ bubblewrap ]}
    '';

  meta = {
    description = "Digital audio workstation";
    longDescription = ''
      Bitwig Studio is a multi-platform music-creation system for
      production, performance and DJing, with a focus on flexible
      editing tools and a super-fast workflow.
    '';
    homepage = "https://www.bitwig.com/";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    maintainers = with lib.maintainers; [
      bfortz
      eleina
      michalrus
      mrVanDalo
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "bitwig-studio";
  };
})
