# vm-rotator-b — native (no docker) opencode + opencode-ip-rotator QA VM.
#
# Runs upstream github.com/alztrk/opencode-ip-rotator (rev fd8d86ff,
# Option 2 "Local Native Execution" from its README) as two NixOS systemd
# services sharing one state dir, plus the opencode CLI package and a
# declarative opencode.jsonc pointing at the local proxy.
#
# TEST-ONLY: user `inti` with test password `vm-test` (see common.nix).
# No disko, no LUKS, no desktop, no hardware-configuration, no real secrets.
# Port 8001 (rotator control plane) is loopback-only: the firewall allows
# only 22 + 8000, and QEMU forwards only 8000/22 to the host.
{ lib, pkgs, ... }:
let
  # Pinned via `nurl ... fd8d86ff06c5320fb11d28e86717154ba63603c5` — never a placeholder.
  upstream = pkgs.fetchFromGitHub {
    owner = "alztrk";
    repo = "opencode-ip-rotator";
    rev = "fd8d86ff06c5320fb11d28e86717154ba63603c5";
    hash = "sha256-AfRsKgex64EyIU98sZUkKtno0IIZ4tzkp3QjEthbt+M=";
  };
  # README requirements.txt: fastapi, uvicorn[standard], pydantic,
  # curl_cffi, jinja2, prometheus-client (standard extra skipped: uvloop
  # not needed for QA; h11 transport is enough).
  pyEnv = pkgs.python3.withPackages (p: [
    p.fastapi
    p.uvicorn
    p.pydantic
    p."curl-cffi"
    p.jinja2
    p.prometheus-client
  ]);
  stateDir = "/var/lib/opencode-ip-rotator";
  # Env overrides (NOT /app/data defaults): single shared state dir,
  # proxy on loopback :8000, rotator control plane on loopback :8001.
  rotatorEnv = {
    METRICS_DB_PATH = "${stateDir}/metrics.db";
    PROXY_LIST_FILE = "${stateDir}/proxies.txt";
    OPENCODE_ZEN_HOST = "127.0.0.1";
    OPENCODE_ZEN_PORT = "8000";
    WARP_ROTATOR_URL = "http://127.0.0.1:8001";
  };
in
{
  imports = [
    ./common.nix
    ./rotator-watchdog.nix
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = lib.mkForce "vm-rotator-b";

  # Headless; host runs hot. NOTE: vmVariant is a full machine submodule
  # (not flat keys) — resources nest under `virtualisation` (see tty.nix).
  virtualisation.vmVariant = lib.mkForce {
    virtualisation = {
      memorySize = 2048;
      cores = 2;
      graphics = false;
    };
  };

  # Serial console: serial-getty@ttyS0 spawns from this cmdline.
  boot.kernelParams = [ "console=ttyS0,115200n8" ];

  # WARP needs /dev/net/tun.
  boot.kernelModules = [ "tun" ];

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = lib.mkDefault true;
  };

  # Mutual watchdog: B watches A. Peer is reached via the slirp host gateway
  # (10.0.2.2) at the HOST port forwarded to A's sshd (host 2223 -> A:22;
  # this VM's own forward is host 2224 -> B:22). Probe runs inside the peer
  # over that SSH channel (see rotator-watchdog.nix header).
  services.rotator-watchdog = {
    enable = true;
    ownName = "vm-rotator-b";
    peer = {
      sshPort = 2223;
      proxyPort = 8000;
      hostKeyAlias = "vm-rotator-a";
    };
  };

  # Throwaway test-only peer-SSH keypair (see rotator-watchdog-key.pub
  # header). Private half deployed 0600, mirroring the common.nix
  # environment.etc test-key pattern; peer adds our pubkey below so its
  # watchdog can ssh in as inti (BatchMode, passwordless).
  environment.etc."rotator-watchdog-key" = {
    source = ./rotator-watchdog-key;
    mode = "0600";
  };
  users.users.inti.openssh.authorizedKeys.keys =
    let
      lines = lib.splitString "\n" (builtins.readFile ./rotator-watchdog-key.pub);
    in
    builtins.filter (l: l != "" && !(lib.hasPrefix "#" l)) lines;

  # 8001 stays loopback-only: allow only ssh + proxy port.
  networking.firewall.enable = lib.mkForce true;
  networking.firewall.allowedTCPPorts = [
    22
    8000
  ];

  # cloudflare-warp is unfree; allow only it (nothing else unfree here).
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "cloudflare-warp" ];
  services.cloudflare-warp = {
    enable = true;
    openFirewall = false;
  };

  # There is NO NixOS programs.opencode option (home-manager-only, and VMs
  # do not enable home-manager) — ship the CLI as a system package.
  environment.systemPackages = [ pkgs.opencode ];

  # Plant the fetched source into the shared state dir. server.py does
  # `from rotator import ...`, so both files (plus rate_limits.py,
  # templates/, tests/) must share one directory — symlinks keep it simple
  # and declarative.
  systemd.tmpfiles.rules = [
    "d ${stateDir} 0755 root root -"
    "L+ ${stateDir}/server.py - - - - ${upstream}/server.py"
    "L+ ${stateDir}/rotator.py - - - - ${upstream}/rotator.py"
    "L+ ${stateDir}/rate_limits.py - - - - ${upstream}/rate_limits.py"
    "L+ ${stateDir}/templates - - - - ${upstream}/templates"
    "L+ ${stateDir}/tests - - - - ${upstream}/tests"
  ];

  # README "Option 2: Local Native Execution", step 2: rotator background
  # service. Binds hardcoded 0.0.0.0:8001 upstream — loopback-only here via
  # the firewall above (QEMU forwards only 8000/22 to the host anyway).
  systemd.services.rotator = {
    description = "opencode-ip-rotator WARP rotator (control plane 8001, loopback only)";
    wantedBy = [ "multi-user.target" ];
    after = [
      "network-online.target"
      "cloudflare-warp.service"
    ];
    wants = [ "network-online.target" ];
    environment = rotatorEnv;
    # rotator.py shells out to `warp-cli` — must be on the unit's PATH
    # (systemd default PATH lacks /run/current-system/sw/bin resolution
    # for this lookup; journal showed "WARP CLI not available locally").
    path = [
      pkgs.cloudflare-warp
      pkgs.curl
    ];
    serviceConfig = {
      Type = "simple";
      WorkingDirectory = stateDir;
      ExecStart = "${pyEnv}/bin/python ${stateDir}/rotator.py";
      Restart = "on-failure";
      RestartSec = "5s";
      StateDirectory = "opencode-ip-rotator";
    };
  };

  # README step 3: proxy server on 127.0.0.1:8000. After+Requires rotator
  # (its /metrics + /api/rotate call back to WARP_ROTATOR_URL).
  systemd.services.ip-rotator-proxy = {
    description = "opencode-ip-rotator proxy server (127.0.0.1:8000)";
    wantedBy = [ "multi-user.target" ];
    after = [ "rotator.service" ];
    requires = [ "rotator.service" ];
    environment = rotatorEnv;
    serviceConfig = {
      Type = "simple";
      WorkingDirectory = stateDir;
      ExecStart = "${pyEnv}/bin/python ${stateDir}/server.py";
      Restart = "on-failure";
      RestartSec = "5s";
      StateDirectory = "opencode-ip-rotator";
    };
  };

  # README "OpenAI-Compatible Provider (Default)" — declarative equivalent
  # of what `python setup.py` would write, WITHOUT running setup.py (it
  # strips comments and omits the npm field). Planted at activation so
  # /home/inti exists and ownership is inti (tmpfiles `f` cannot assume
  # the user exists yet at tmpfiles-setup time).
  system.activationScripts.opencode-zen-config = {
    deps = [ "users" ];
    text = ''
      mkdir -p /home/inti/.config/opencode
      cat > /home/inti/.config/opencode/opencode.jsonc <<'EOF'
      {
        "$schema": "https://opencode.ai/config.json",
        "provider": {
          "opencode-zen-local": {
            "npm": "@ai-sdk/openai-compatible",
            "options": {
              "baseURL": "http://127.0.0.1:8000/v1",
              "apiKey": "any"
            },
            "name": "OpenCode Zen Local Proxy"
          }
        }
      }
      EOF
      chown -R inti:users /home/inti/.config/opencode
      chmod 644 /home/inti/.config/opencode/opencode.jsonc
    '';
  };
}
