{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.modules.oplire = {
    enable = lib.mkEnableOption "oplire - OpenCode Limit Reset + Anthropic Proxy Bridge";
  };

  config = lib.mkIf config.modules.oplire.enable {
    # oplire binary + its runtime dependencies colocated near the package definition
    # pkgs/oplire/default.nix handles build deps: rustPlatform, pkg-config, openssl
    environment.systemPackages = with pkgs; [
      oplire # our custom package pkgs/oplire (2.4.0)
      cloudflare-warp # runtime opt-depends for WARP reset (warp-cli)
    ];

    # Persist warp registration across impermanence reboots
    environment.persistence."/persist".directories = lib.optionals config.modules.impermanence.enable [
      "/var/lib/cloudflare-warp"
    ];
  };
}
