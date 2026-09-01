{
  lib,
  craneLib,
  fetchFromGitHub,
  pkg-config,
  perl,
  cmake,
  installShellFiles,
  zlib,
  openssl,
  makeWrapper,
  tmux,
  git,
  docker,
  podman,
}:
let
  version = "1.15.1";
  rawSrc = fetchFromGitHub {
    owner = "agent-of-empires";
    repo = "agent-of-empires";
    rev = "v${version}";
    hash = "sha256-5/Ia0Nx6J70bgCzyfGi2pxnAa8jukvH0Vn1P/L0MQb8=";
  };
  # runtime deps kept near package (advanced: colocated)
  runtimeDeps = [
    tmux
    git
    docker
    podman
  ];
  commonArgs = {
    pname = "agent-of-empires";
    inherit version;
    strictDeps = true;
    src = rawSrc;
    nativeBuildInputs = [
      pkg-config
      perl
      cmake
      installShellFiles
    ];
    buildInputs = [
      zlib
      openssl
    ];
  };
  cargoArtifacts = craneLib.buildDepsOnly commonArgs;
in
craneLib.buildPackage (
  commonArgs
  // {
    inherit cargoArtifacts;
    cargoExtraArgs = "--package agent-of-empires";
    doCheck = false;
    postInstall = ''
      installShellCompletion --cmd aoe --bash <($out/bin/aoe completion bash) --fish <($out/bin/aoe completion fish) --zsh <($out/bin/aoe completion zsh)
      wrapProgram $out/bin/aoe --prefix PATH : ${lib.makeBinPath runtimeDeps}
    '';
    nativeBuildInputs = commonArgs.nativeBuildInputs ++ [ makeWrapper ];
    meta = with lib; {
      description = "Terminal session manager for AI coding agents (tmux + worktrees + Docker)";
      longDescription = ''
        Agent of Empires (AoE) - session manager for AI coding agents on Linux/macOS.
        Built on tmux, runs agents in parallel across branches with Docker/Podman sandboxing.
        Supports Claude Code, OpenCode, Gemini CLI, etc. TUI + web dashboard.
      '';
      homepage = "https://www.agent-of-empires.com";
      license = licenses.mit;
      platforms = platforms.unix;
      mainProgram = "aoe";
    };
  }
)
