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
  bash,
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
    # xonsh is not POSIX-compatible for the protected launch script
    # quoting (see src/session/environment.rs NON_POSIX_SHELLS). Upstream
    # only lists fish/nu/pwsh; without this aoe does `exec xonsh /tmp/aoe-pane-env-*`
    # which never deletes the sentinel -> "Pane did not consume its protected
    # launch script" (src/tmux/session.rs:519). Force bash for that wrapper.
    postPatch = ''
      substituteInPlace src/session/environment.rs --replace-fail 'const NON_POSIX_SHELLS: &[&str] = &["fish"' 'const NON_POSIX_SHELLS: &[&str] = &["xonsh", "fish"'
    '';
    doCheck = false;
    postInstall = ''
      installShellCompletion --cmd aoe --bash <($out/bin/aoe completion bash) --fish <($out/bin/aoe completion fish) --zsh <($out/bin/aoe completion zsh)
      wrapProgram $out/bin/aoe --prefix PATH : ${lib.makeBinPath runtimeDeps} --set SHELL "${bash}/bin/bash"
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
