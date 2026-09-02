{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  openssl,
}:
rustPlatform.buildRustPackage rec {
  pname = "oplire";
  version = "2.4.0";

  src = fetchFromGitHub {
    owner = "BerkeOruc";
    repo = "oplire";
    rev = "v${version}";
    hash = "sha256-GE1v5IIbJfHSC4HNoL3LReKnBc3D/L8RMJj3m80ngcg=";
  };

  cargoLock = {
    lockFile = ./Cargo.lock;
  };

  postPatch = ''
    cp ${./Cargo.lock} Cargo.lock
    # NixOS module is cloudflare-warp.service; upstream hardcodes warp-svc.service
    substituteInPlace src/warp/resolver.rs --replace "warp-svc" "cloudflare-warp"
    substituteInPlace src/main.rs --replace "warp-svc" "cloudflare-warp" || true
  '';

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ openssl ];

  doCheck = false;

  meta = with lib; {
    description = "OpenCode Limit Reset + Anthropic Proxy Bridge";
    homepage = "https://github.com/BerkeOruc/oplire";
    license = licenses.mit;
    mainProgram = "oplire";
    platforms = platforms.linux;
  };
}
