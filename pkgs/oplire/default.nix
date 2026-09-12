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
    # 95w: native-backend fork (ko0/ra4/5uj + session cache + stream-turn anchor fix + models-parse WARN); version unchanged (2.4.0).
    owner = "plant7403";
    repo = "oplire";
    rev = "80f7ea5c2083bae68d7254844e6c836c1cf8b2f1";
    hash = "sha256-WiWgq9jWM0xGa8rCEcafh7a9gdA6x4Xj70dmyxodxQg=";
  };

  cargoLock = {
    lockFile = ./Cargo.lock;
  };

  # Fork fixes without an upstream rev bump: CLI `reset` via the blessed
  # oplire-reset unit (+ quick-reset honesty warnings), quota-body shapes
  # joining HTTP 429 as auto-reset triggers, 60s per-request timeouts on
  # every upstream client, OPLIRE_API_KEY env support on Daemon/Proxy/Connect
  # api_key (ps-clean daemon: no --api-key on the cmdline).
  patches = [
    ./reset-cli.patch
    ./quota-trigger.patch
    ./client-timeouts.patch
    ./native-tool-alias.patch
    ./api-key-env.patch
  ];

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
