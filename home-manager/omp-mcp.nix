# User-level MCP servers for omp (~/.omp/agent/mcp.json). Server definitions
# live only in mcp.json, not config.yml. `nix-mcp` is on PATH via
# environment.systemPackages (hosts/stellar/configuration.nix).
#
# context7 is the documentation-lookup server carried over from the retired
# home-manager/opencode.nix (there it was `npx -y @upstash/context7-mcp@4.0.4`).
# omp's schema is { command, args, env } per stdio server, not opencode's
# { type = "local"; command = [ ... ]; }. npx/node are not on this host's PATH,
# so take the nixpkgs package: pinned, hermetic, no npm download at startup,
# and no API key needed for the anonymous rate limit.
{ pkgs, ... }:
{
  home.file.".omp/agent/mcp.json".text = builtins.toJSON {
    mcpServers = {
      nix = {
        command = "nix-mcp";
      };
      context7 = {
        command = pkgs.lib.getExe pkgs.context7-mcp;
      };
    };
  };
}
