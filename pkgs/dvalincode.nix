{
  lib,
  stdenv,
  fetchzip,
  autoPatchelfHook,
  glibc,
}:
let
  version = "0.18.0";
in
stdenv.mkDerivation {
  pname = "dvalincode";
  inherit version;

  src = fetchzip {
    url = "https://github.com/arthurpanhku/dvalincode/releases/download/v${version}/dvalincode-v${version}-linux-x64.tar.gz";
    hash = "sha256-LETcKGdWmZGdJMv2sw+PyyTW65akLky/e2zD6bsa2Pg=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ glibc ];

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 dvalincode-linux-x64 "$out/bin/dvalincode"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Independent security verification for code written by humans and AI agents";
    homepage = "https://github.com/arthurpanhku/dvalincode";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "dvalincode";
  };
}
