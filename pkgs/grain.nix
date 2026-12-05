{
  lib,
  stdenvNoCC,
  fetchurl,
}:
let
  version = "0.11.2";
  agentArch = if stdenvNoCC.hostPlatform.isAarch64 then "arm64" else "amd64";
  src = fetchurl {
    url =
      if stdenvNoCC.hostPlatform.isAarch64 then
        "https://github.com/cxdy/grain/releases/download/v${version}/grain_linux_arm64.tar.gz"
      else
        "https://github.com/cxdy/grain/releases/download/v${version}/grain_linux_amd64.tar.gz";
    hash =
      if stdenvNoCC.hostPlatform.isAarch64 then
        "sha256-RUeHD0QQ7YwTRo41mqhAojOruuTEXjzIIMJ7Gf520qs="
      else
        "sha256-TFuu9FjiNVe5cfVTrG/mJL3x1QQRlQ21w0kvzWvcueg=";
  };
  agentSrc = fetchurl {
    url =
      if stdenvNoCC.hostPlatform.isAarch64 then
        "https://github.com/cxdy/grain/releases/download/v${version}/grain-agent-linux-arm64.tar.gz"
      else
        "https://github.com/cxdy/grain/releases/download/v${version}/grain-agent-linux-amd64.tar.gz";
    hash =
      if stdenvNoCC.hostPlatform.isAarch64 then
        "sha256-+uWA3ZcUtIzCwS9L+PwI0/2HMUlNnZPgASvirmE+swg="
      else
        "sha256-E2M7wEt79El00yttl314+kGx1fK7HJNEOhcnsPM5kC4=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "grain";
  inherit version src;

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;
  dontCheck = true;

  installPhase = ''
    runHook preInstall

    mkdir -p grain-unpacked agent-unpacked
    tar -xzf "$src" -C grain-unpacked grain
    tar -xzf ${agentSrc} -C agent-unpacked grain-agent
    install -Dm755 grain-unpacked/grain "$out/bin/grain"
    install -Dm755 agent-unpacked/grain-agent "$out/bin/grain-agent-linux-${agentArch}";

    runHook postInstall
  '';

  meta = with lib; {
    description = "MicroVM CLI for fast, isolated Linux guests";
    homepage = "https://github.com/cxdy/grain";
    license = licenses.asl20;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    mainProgram = "grain";
  };
}
