# Orphan skills — MOVED (omp-first cutover, 2026-10-11).
#
# This file used to vendor 7 skills that lived only under
# ~/.config/opencode/skills/ with no repo source (beads: my-little-flake-rj0n,
# Aug-31 vintage). Bodies are byte-identical copies of the live dirs; never edit
# a vendored copy to fix drift — re-copy from live after an owner-side update.
#
# omp is now the daily driver and scans ~/.agents/skills natively, so every one
# of those 7 skills (clonedeps, codemap, deepwork, reflect, simplify,
# verification-planning, worktrees) plus all 7 of their sidecar files
# (clonedeps/codemap.md, clonedeps/README.md, codemap/codemap.md,
# codemap/README.md, codemap/scripts, simplify/codemap.md, simplify/README.md)
# now deploy from home-manager/skills.nix to ~/.agents/skills/<name>/.
#
# The old wiring here — programs.opencode.settings.skills (opencode rendered
# skills/<name>/SKILL.md from its own JSON config) and
# xdg.configFile."opencode/skills/..." sidecars — is gone. Coverage was verified
# skill-by-skill before the move; nothing was dropped.
#
# This file intentionally deploys nothing. It is kept (not deleted) so the
# import in home.nix and the beads provenance trail stay intact.
{ }
