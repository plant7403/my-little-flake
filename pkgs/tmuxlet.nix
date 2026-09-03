{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage rec {
  pname = "tmuxlet";
  version = "0.5.1";

  src = fetchFromGitHub {
    owner = "truefrontier";
    repo = "tmuxlet";
    rev = "v${version}";
    hash = "sha256-DbSH3BtXL5MGCFXpcKkiYiBAwdVshw43ZK3ous1sb6s=";
  };

  cargoHash = "sha256-q5go5rI8sl3kYXXGWvNaFr0xPWs4mf9dw54LTHuYirk=";

  meta = with lib; {
    description = "Run interactive coding CLIs through tmux with a claude -p style interface";
    homepage = "https://github.com/truefrontier/tmuxlet";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "tmuxlet";
  };
}
