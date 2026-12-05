{
  lib,
  stdenvNoCC,
  fetchurl,
}:
let
  version = "0.4.4";
  src = fetchurl {
    url = "https://github.com/SteelCrab/firecrab/releases/download/v${version}/firecrab-host-x86_64-gnu.tar.gz";
    hash = "sha256-CsZiDvoCDxE9DwsWRLgF+fMBH1IXPxYVmMeTOXhhBVs=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "firecrab";
  inherit version src;

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;
  dontCheck = true;

  installPhase = ''
    runHook preInstall

    mkdir -p firecrab-unpacked
    tar -xzf "$src" -C firecrab-unpacked
    install -Dm755 firecrab-unpacked/firecrab "$out/bin/firecrab"
    for bin in firecrab-api firecrab-helper firecrab-net-helper firecrab-ingress firecrab-guest-console extract-vmlinux extract-arm64-image; do
      install -Dm755 "firecrab-unpacked/$bin" "$out/lib/firecrab/$bin"
    done
    mkdir -p "$out/share/firecrab"
    cp -r firecrab-unpacked/dashboard "$out/share/firecrab/dashboard"

    runHook postInstall
  '';

  meta = with lib; {
    description = "FireCrab host CLI, API, helper and dashboard";
    homepage = "https://github.com/SteelCrab/firecrab";
    license = licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "firecrab";
  };
}
