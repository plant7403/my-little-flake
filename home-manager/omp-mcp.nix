# User-level MCP servers for omp (~/.omp/agent/mcp.json). Server definitions
# live only in mcp.json, not config.yml. `nix-mcp` is on PATH via
# environment.systemPackages (hosts/stellar/configuration.nix).
{ ... }:
{
  home.file.".omp/agent/mcp.json".text = builtins.toJSON {
    mcpServers.nix = {
      command = "nix-mcp";
    };
  };
}
