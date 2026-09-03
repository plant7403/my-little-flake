{
  lib,
  stdenv,
  fetchFromGitHub,
}:
stdenv.mkDerivation {
  pname = "pi-mem";
  version = "unstable-2026-07-21";
  dontBuild = true;
  dontConfigure = true;
  dontCheck = true;

  src = fetchFromGitHub {
    owner = "jo-inc";
    repo = "pi-mem";
    rev = "ffb706b8805d64e04919ceff4c82084a67504e5d";
    hash = "sha256-Oa/+BfXFdArylDYB0Z/mPqv799n7nYguFbmKnCp1ac4=";
  };

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/pi-mem" "$out/bin"
    cp -r . "$out/share/pi-mem/"
    cat > "$out/bin/pi-mem" <<'SCRIPT'
    #!${stdenv.shell}
    set -eu
    payload="$(dirname "$(readlink -f "$0")")/../share/pi-mem"
    case "''${1---help}" in
      --version |-V)
        echo "pi-mem unstable-2026-07-21"
        ;;
      *)
        echo "pi-mem unstable-2026-07-21 - Plain-Markdown persistent memory for AI coding agents"
        echo ""
        echo "Payload: $payload"
        echo "Extension entry: $payload/index.ts"
        echo ""
        echo "This is a pi-coding-agent extension package (data-only); there is no daemon."
        echo "Point the pi agent at the payload directory to load the extension."
        ;;
    esac
    SCRIPT
    chmod +x "$out/bin/pi-mem"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Plain-Markdown persistent memory for AI coding agents — data-only skill package for herdr";
    homepage = "https://github.com/jo-inc/pi-mem";
    license = licenses.mit;
    platforms = platforms.all;
    mainProgram = "pi-mem";
  };
}
