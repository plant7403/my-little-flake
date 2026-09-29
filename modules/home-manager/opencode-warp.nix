# Proxy env scoped to opencode launch paths only (Option A companion).
# Nothing global: no home.sessionVariables, so the rest of the user
# session keeps direct egress. Applies when programs.opencode is enabled.
{
  lib,
  pkgs,
  config,
  ...
}:
let
  proxyEnv = [
    # Bun honours HTTP(S)_PROXY/ALL_PROXY but IGNORES socks5:// values,
    # so the scheme must be http:// even though :40000 also speaks SOCKS5.
    "HTTP_PROXY=http://127.0.0.1:40000"
    "HTTPS_PROXY=http://127.0.0.1:40000"
    "ALL_PROXY=http://127.0.0.1:40000"
    "NO_PROXY=127.0.0.1,localhost,::1,100.0.0.0/8,192.168.0.0/16,10.0.0.0/8"
  ];
in
{
  config = lib.mkIf config.programs.opencode.enable {
    # Server paths: web serve unit + lock-triggered background dispatcher.
    # (Free-form unit attrs: harmless if a unit name ever changes upstream.)
    systemd.user.services.opencode-web.Service.Environment = proxyEnv;
    systemd.user.services.opencode-background.Service.Environment = proxyEnv;

    # TUI / manual / agent-spawned paths: `opencode-warp "$@"` execs the
    # plain binary with the proxy env. Point agent-manager
    # (tools.opencode.command) and workmux (command: opencode) at this
    # name to cover spawned sessions too.
    home.file.".local/bin/opencode-warp" = {
      executable = true;
      text = ''
        #!${pkgs.runtimeShell}
        export HTTP_PROXY=http://127.0.0.1:40000
        export HTTPS_PROXY=http://127.0.0.1:40000
        export ALL_PROXY=http://127.0.0.1:40000
        export NO_PROXY=127.0.0.1,localhost,::1,100.0.0.0/8,192.168.0.0/16,10.0.0.0/8
        exec ${lib.getExe pkgs.opencode} "$@"
      '';
    };
  };
}
