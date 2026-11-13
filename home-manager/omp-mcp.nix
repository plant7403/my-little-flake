# User-level MCP servers for omp (~/.omp/agent/mcp.json). Server definitions
# live only in mcp.json, not config.yml. `nix-mcp` is on PATH via
# environment.systemPackages (hosts/stellar/configuration.nix).
#
# context7 is the documentation-lookup server carried over from the retired
# home-manager/opencode.nix. omp's schema is { command, args, env } per server
# (stdio), not opencode's { type = "local"; command = [ ... ]; }, so the npx
# invocation is split into command + args. The version stays pinned here
# instead of floating with `npx -y`, and no API key is required for the
# anonymous rate limit.
{ ... }:
{
  home.file.".omp/agent/mcp.json".text = builtins.toJSON {
    mcpServers = {
      nix = {
        command = "nix-mcp";
      };
      context7 = {
        command = "npx";
        args = [
          "-y"
          "@upstash/context7-mcp@4.0.4"
        ];
      };
    };
  };
}
