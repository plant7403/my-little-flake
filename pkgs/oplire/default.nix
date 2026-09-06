{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  openssl,
  nix-update-script,
}:
rustPlatform.buildRustPackage rec {
  pname = "oplire";
  version = "2.4.0";

  src = fetchFromGitHub {
    # 95w: native-backend fork (ko0/ra4/5uj + session cache + stream-turn anchor fix); version unchanged (2.4.0).
    owner = "plant7403";
    repo = "oplire";
    rev = "21bc66aa53e8d0678e55dd6dcb77ceec9b86d600";
    hash = "sha256-OpR8Me1XGRbEYQXas7Rqmv4vMuKpxGZN5nS76DwDQZc=";
  };

  cargoLock = {
    lockFile = ./Cargo.lock;
  };

  strictDeps = true;

  postPatch = ''
    cp ${./Cargo.lock} Cargo.lock
    # NixOS unit is cloudflare-warp.service; upstream hardcodes warp-svc.service
    substituteInPlace src/warp/resolver.rs --replace-fail "warp-svc" "cloudflare-warp"
    substituteInPlace src/main.rs --replace-fail "warp-svc" "cloudflare-warp" || true
  '';

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ openssl ];

  # No upstream test suite; skip to keep closure lean and build fast.
  doCheck = false;

  passthru.updateScript = nix-update-script { };

  meta = with lib; {
    description = "OpenCode Limit Reset + Anthropic Proxy Bridge (local-only)";
    longDescription = ''
      Local-only dual-purpose tool: WARP IP rotation for rate-limit recovery
      plus Anthropic-compatible proxy on loopback (127.0.0.1:8080) fronting
      local opencode serve for agents like claude, pi, hermes.
      Upstream stays loopback by design; no remote API.
    '';
    homepage = "https://github.com/BerkeOruc/oplire";
    changelog = "https://github.com/BerkeOruc/oplire/releases/tag/v${version}";
    license = licenses.mit;
    mainProgram = "oplire";
    platforms = platforms.linux;
  };
}
