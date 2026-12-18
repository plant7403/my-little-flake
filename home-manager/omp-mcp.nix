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
#
# deepwiki is a hosted Streamable-HTTP server (no API key, public GitHub repos
# only); omp schema: { type = "http"; url = ...; }. Not "sse": compat-only.
# appwrite is the hosted Appwrite MCP endpoint (project/workspace auth handled by the server).
#
# sops-mcp (on PATH via systemPackages) gets only the age PUBLIC key; mutation
# tools need the owner to export SOPS_AGE_KEY in the omp launch env.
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
      deepwiki = {
        type = "http";
        url = "https://mcp.deepwiki.com/mcp";
      };
      appwrite = {
        type = "http";
        url = "https://mcp.appwrite.io";
      };
      # sentry is the hosted Sentry MCP endpoint (OAuth handled by the server).
      sentry = {
        type = "http";
        url = "https://mcp.sentry.dev/mcp";
      };
      # rish-mcp: phone shell over MCP. AI_TOKEN stays in relay.env; omp reads
      # it at connect time via !command, so no secret is committed here.
      phone = {
        type = "http";
        url = "http://127.0.0.1:8080/mcp";
        headers.Authorization = "!printf 'Bearer %s' \"$(sed -n 's/^AI_TOKEN=//p' /home/inti/.config/rish-mcp/relay.env | head -1)\"";
      };
      sops-mcp = {
        command = "sops-mcp";
        env.SOPS_MCP_AGE_PUBLIC_KEY = "age1e7cxv78jqty3v8rxv7uzerz7eef0fyqj9wafg30thm20xa8lpyaq9sr3us";
      };
    };
  };
}
