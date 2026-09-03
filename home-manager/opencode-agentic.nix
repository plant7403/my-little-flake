# Cluster444/agentic: modular agents + workflow commands for opencode.
# Only agent/*.md and command/*.md are wired (no CLI packaging needed).
# command/plan.md deliberately EXCLUDED: likely collides with the
# opencode-plan-manager plugin's /plan (heavily used via .omo/plans).
# Kept in its own file (not opencode.nix) so the generated file-link map
# doesn't collide with opencode.nix's per-file xdg.configFile assignments.
{ lib, pkgs, ... }:
let
  agenticSrc = pkgs.fetchFromGitHub {
    owner = "Cluster444";
    repo = "agentic";
    rev = "3a3915310d3d03d4a45114b7b0c0a17c34bf0e8b";
    hash = "sha256-t04qWLkQ5f6quqek9XutV/xiKH71y8cmth/frnTGB8Y=";
  };
  agenticAgents = [
    "codebase-analyzer"
    "codebase-locator"
    "codebase-pattern-finder"
    "thoughts-analyzer"
    "thoughts-locator"
    "web-search-researcher"
  ];
  agenticCommands = [
    "commit"
    "execute"
    "research"
    "review"
    "ticket"
  ];
in
{
  xdg.configFile =
    lib.mergeAttrsList (
      map (n: {
        "opencode/agents/${n}.md".source = "${agenticSrc}/agent/${n}.md";
      }) agenticAgents
    )
    // lib.mergeAttrsList (
      map (n: {
        "opencode/command/${n}.md".source = "${agenticSrc}/command/${n}.md";
      }) agenticCommands
    );
}
