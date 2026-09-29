# Per-app WARP egress for opencode (Option A: warp-cli proxy mode).
# In proxy mode warp-svc serves loopback 127.0.0.1:40000 (HTTP CONNECT +
# SOCKS5) and installs NO default route, so only processes with the proxy
# env vars egress via WARP. The rest of the system is untouched.
# Applies automatically whenever services.cloudflare-warp is enabled, so
# no host edit is needed (hosts/stellar/configuration.nix already sets it).
{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.services.cloudflare-warp.enable {
    # Proxy mode is MASQUE-only; 2408 is the WireGuard port. The stock
    # openFirewall rule would document the wrong protocol, and outbound is
    # unrestricted on the default nftables ruleset anyway. Force it off
    # here instead of editing the (lane-dirty) host config.
    services.cloudflare-warp.openFirewall = lib.mkForce false;

    # Impermanent host: registration state must survive reboot, otherwise
    # every boot mints a fresh WARP device (new egress IP + Zero Trust
    # device-list churn). tmpfiles creates the dir empty on fresh boot.
    environment.persistence."/persist".directories = lib.mkIf config.modules.impermanence.enable [
      "/var/lib/cloudflare-warp"
    ];

    # Proxy mode is not part of the nixpkgs module: drive warp-cli from a
    # oneshot after warp-svc is up. --accept-tos keeps it non-interactive.
    # Idempotent: `registration new` is a no-op once a device exists.
    systemd.services.cloudflare-warp-proxy-mode = {
      description = "Put WARP into local proxy mode for per-app egress (opencode)";
      after = [ "cloudflare-warp.service" ];
      wants = [ "cloudflare-warp.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        WorkingDirectory = config.services.cloudflare-warp.rootDir;
      };
      path = [ pkgs.cloudflare-warp ];
      script = ''
        warp-cli --accept-tos registration new || true
        warp-cli --accept-tos tunnel protocol set MASQUE
        warp-cli --accept-tos mode proxy
        warp-cli --accept-tos proxy port 40000
        warp-cli --accept-tos connect
      '';
    };
  };
}
