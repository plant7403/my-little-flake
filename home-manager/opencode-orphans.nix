# Orphan skills vendored into the repo (beads: my-little-flake-rj0n).
#
# These 7 skills lived only under ~/.config/opencode/skills/ (Aug-31 vintage,
# no repo source) while the workflow-audit requires every skill to trace to
# exactly one repo file. Bodies are byte-identical copies of the live dirs;
# never edit the vendored copies to fix drift — re-copy from live after an
# owner-side skill update, then rebuild.
#
# Wiring mirrors home-manager/opencode.nix: SKILL.md bodies ship via
# programs.opencode.settings.skills (opencode renders skills/<name>/SKILL.md
# from its JSON config); sidecar files that resolve relative to the skill dir
# ship via xdg.configFile like build-with-exa/references.
{
  programs.opencode.settings.skills = {
    clonedeps = builtins.readFile ./opencode/clonedeps/SKILL.md;
    codemap = builtins.readFile ./opencode/codemap/SKILL.md;
    deepwork = builtins.readFile ./opencode/deepwork/SKILL.md;
    reflect = builtins.readFile ./opencode/reflect/SKILL.md;
    simplify = builtins.readFile ./opencode/simplify/SKILL.md;
    verification-planning = builtins.readFile ./opencode/verification-planning/SKILL.md;
    worktrees = builtins.readFile ./opencode/worktrees/SKILL.md;
  };

  # Sidecars that resolve relative to their skill dir (mirrors the
  # skills/build-with-exa/references pattern in opencode.nix).
  xdg.configFile."opencode/skills/clonedeps/codemap.md".source = ./opencode/clonedeps/codemap.md;
  xdg.configFile."opencode/skills/clonedeps/README.md".source = ./opencode/clonedeps/README.md;
  xdg.configFile."opencode/skills/codemap/codemap.md".source = ./opencode/codemap/codemap.md;
  xdg.configFile."opencode/skills/codemap/README.md".source = ./opencode/codemap/README.md;
  xdg.configFile."opencode/skills/codemap/scripts" = {
    source = ./opencode/codemap/scripts;
    recursive = true;
  };
  xdg.configFile."opencode/skills/simplify/codemap.md".source = ./opencode/simplify/codemap.md;
  xdg.configFile."opencode/skills/simplify/README.md".source = ./opencode/simplify/README.md;
}
