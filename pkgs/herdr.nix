{
  lib,
  stdenvNoCC,
  fetchurl,
  installShellFiles,
}:
let
  version = "0.9.1";
  src = fetchurl {
    url = "https://github.com/herdrdev/herdr/releases/download/v${version}/herdr-linux-x86_64";
    hash = "sha256-KgL+0WvrZR7wBuHUPwSPZSyk3FitBTzS1ERQVj1cVLc=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "herdr";
  inherit version src;

  dontUnpack = true;
  dontBuild = true;
  dontConfigure = true;
  dontCheck = true;

  nativeBuildInputs = [ installShellFiles ];

  installPhase = ''
    runHook preInstall

    install -Dm755 "$src" "$out/bin/herdr"

    # Generate completions via herdr's built-in generator
    "$out/bin/herdr" completion bash > /tmp/herdr.bash 2>/dev/null || true
    "$out/bin/herdr" completion fish > /tmp/herdr.fish 2>/dev/null || true
    "$out/bin/herdr" completion zsh  > /tmp/herdr.zsh  2>/dev/null || true
    installShellCompletion       --bash /tmp/herdr.bash       --fish /tmp/herdr.fish       --zsh  /tmp/herdr.zsh 2>/dev/null || true

    runHook postInstall
  '';

  meta = with lib; {
    description = "Agent multiplexer that lives in your terminal — persistent sessions, agent state awareness, and an agent-callable API";
    homepage = "https://herdr.dev";
    license = licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "herdr";
    longDescription = ''
      Herdr is a background server that owns the terminals your coding agents
      run in. Sessions survive lid-close, network drops, and reboots. The
      sidebar shows whether each agent is working, blocked, or idle.
    '';
  };
}
