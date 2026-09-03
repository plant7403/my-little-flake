# Agent of Empires - prebuilt binary wrapper
#
# PREFERRED: use the upstream flake passthrough instead of building or
# downloading from this file.  Add to your flake inputs:
#
#   aoe = {
#     url = "github:agent-of-empires/agent-of-empires/v1.15.3";
#     inputs.nixpkgs.follows = "nixpkgs";
#   };
#
# Then expose the package:
#
#   packages.x86_64-linux.aoe =
#     let pkgs = nixpkgs.legacyPackages.x86_64-linux;
#     in pkgs.symlinkJoin {
#       name = "aoe-" + inputs.aoe.packages.x86_64-linux.default.version;
#       paths = [ inputs.aoe.packages.x86_64-linux.default ];
#       nativeBuildInputs = [ pkgs.makeWrapper ];
#       postBuild = ''
#         wrapProgram $out/bin/aoe \
#           --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.tmux ]}
#       '';
#     };
#
# This file is the fallback: a fetchurl derivation that pulls the
# prebuilt release binary.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  patchelf,
  makeWrapper,
  # runtime deps
  tmux,
  git,
  docker,
  podman,
  openssl,
  zlib,
}:
let
  version = "1.15.3";
  src = fetchurl {
    url = "https://github.com/agent-of-empires/agent-of-empires/releases/download/v${version}/aoe-linux-amd64.tar.gz";
    hash = "sha256-BQp6dyaWdlbAL6+Ifa1Q+XfWtEfHUdtEAHm6Pfa+diM=";
  };

  runtimeDeps = [
    tmux
    git
    docker
    podman
  ];
in
stdenv.mkDerivation {
  pname = "aoe";
  inherit version src;

  nativeBuildInputs = [
    autoPatchelfHook
    patchelf
    makeWrapper
  ];

  buildInputs = [
    openssl
    zlib
  ];

  # The tarball contains a single binary: aoe-linux-amd64
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin

    install -Dm755 aoe-linux-amd64 $out/bin/aoe

    wrapProgram $out/bin/aoe \
      --prefix PATH : ${lib.makeBinPath runtimeDeps}

    runHook postInstall
  '';

  autoPatchelfIgnoreMissingDeps = [ "*" ];

  meta = with lib; {
    description = "Terminal session manager for AI coding agents (tmux + worktrees + Docker)";
    longDescription = ''
      Agent of Empires (AoE) - session manager for AI coding agents on
      Linux/macOS.  Built on tmux, runs agents in parallel across
      branches with Docker/Podman sandboxing.  Supports Claude Code,
      OpenCode, Gemini CLI, and more.  TUI + web dashboard.
    '';
    homepage = "https://www.agent-of-empires.com";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "aoe";
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
  };
}
