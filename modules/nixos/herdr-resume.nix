# Reopen the agent sessions a reboot killed, as labelled herdr tabs.
#
# Why this exists alongside herdr's own `resume_agents_on_restore`: that key
# restores the SAVED LAYOUT (every pane herdr had when it was killed), which on
# a multi-lane machine means stale sessions from days ago — the Oct-2 cold boot
# in modules/nixos/herdr.nix spun up four of them for nothing. This module is
# the filtered complement: it looks at what the PREVIOUS boot was actually
# working on, drops what is already live, what is too thin to be real work, and
# what is parked on the owner, then creates fresh labelled tabs.
#
# It is deliberately NOT wired to a boot timer. Resume is something you want
# when you sit down at the machine, not something a cold boot does blindly at
# 02:27. Run it by hand (`herdr-resume`, `--dry-run` first) or from an agent.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.herdr.resume;

  # `pkgs.writers.writePython3Bin name attrs path` — the attribute set is
  # `libs`/`libraries` + `meta`, the source file comes last, and the program
  # lands at $out/bin/<name>.
  resumeScript = pkgs.writers.writePython3Bin "herdr-resume" {
    libraries = [ pkgs.python3 ];
    # The nixpkgs python writer runs pycodestyle as a build check. This is a
    # standalone operator tool, not a library: 79-column wrapping of f-strings
    # and blank-line rules would obscure the logic without catching a bug.
    doCheck = false;
  } ./herdr-resume/resume.py;
in
{
  options.services.herdr.resume = {
    enable = lib.mkEnableOption "herdr-resume, to reopen last boot's agent sessions as tabs";

    maxTabs = lib.mkOption {
      type = lib.types.ints.positive;
      default = 6;
      description = ''
        Most tabs to create in one run. Sessions are ranked by how much real
        transcript they hold and how recently they were touched, so the cap
        keeps the sessions you were actually mid-thought on and drops the tail.
      '';
    };

    staggerSeconds = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 4;
      description = ''
        Delay between tab spawns. Parallel agent lanes collide and burn 429
        quota bursts, so never start them all at once.
      '';
    };

    excludeSessionIds = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Session ids never to resume, on top of the live/resumed ones.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = resumeScript;
      defaultText = lib.literalExpression "pkgs.writers.writePython3Bin …";
      description = "The resume tool. Override to wrap it or pin a revision.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # The idempotency state file is deliberately NOT persisted. It is keyed by
    # kernel boot id and pruned on every run, so persisting it would only keep
    # dead files alive; losing it across a reboot costs nothing, because the
    # same sessions are independently caught by the already-live-in-herdr and
    # tab-label checks. `home.persistence` is a home-manager option and does not
    # belong in this NixOS module anyway.
  };
}
