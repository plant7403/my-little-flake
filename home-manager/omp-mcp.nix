# User-level MCP servers for omp (~/.omp/agent/mcp.json). Server definitions
# live only in mcp.json, not config.yml. `nix-mcp` is on PATH via
# environment.systemPackages (hosts/stellar/configuration.nix).
#
# context7 is the documentation-lookup server carried over from the retired
# home-manager/opencode.nix (there it was `npx -y @upstash/context7-mcp@4.0.4`).
# omp's schema is { command, args, env } per stdio server, not opencode's
# { type = "local"; command = [ ... ]; }. npx/node are not on this host's PATH;
# bun is (home-manager/programs.nix), and its install cache already holds
# @upstash/context7-mcp@4.0.4, so bunx starts the pinned version offline-ish.
# nixpkgs' context7-mcp 4.4.4 was the first choice, but substituting its nar
# from cache.nixos.org stalled for 15+ min and a --fallback source build did
# not finish either; revisit that once the binary cache is reachable.
{ ... }:
{
  home.file.".omp/agent/mcp.json".text = builtins.toJSON {
    mcpServers = {
      nix = {
        command = "nix-mcp";
      };
      context7 = {
        command = "bunx";
        args = [
          "@upstash/context7-mcp@4.0.4"
        ];
      };
    };
  };
}
