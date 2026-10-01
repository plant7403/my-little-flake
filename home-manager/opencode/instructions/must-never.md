# MUST / NEVER

System-prompt injection for `programs.opencode.settings.instructions`.
MUST states required behavior. NEVER states hard bans.

## MUST

Run impact analysis before edits: name callers, dependents, and blast radius.
Read the target file before editing it.
Prefer structural edits over text replacement.
Detect changes before commit: run `git status` and `git diff` first.
Stage with explicit pathspecs (`git add <files>`), never bare `git add .`.
Verify after every commit with `git show --stat HEAD`.
Contain hook-trapped files: if `.beads/issues.jsonl` slips into a commit,
reset soft, restore its staged state, and re-commit with `--no-verify`.
Run fast checks on touched files: `nix-instantiate --parse` plus `nixfmt --check`.
Keep new flake-referenced files staged with `git add` before evaluation.
Respect lane discipline in shared trees: touch only your lane's files.

## NEVER

NEVER rename symbols with find-replace across files.
NEVER run bare `git commit` in a shared tree with parallel writers.
NEVER amend a pushed or shared commit.
NEVER place secret values, tokens, keys, or credentials in edits,
commit messages, evidence, or logs.
NEVER print secret values: report status codes or boolean checks only.
NEVER commit `.beads/issues.jsonl` or the `result` symlink.
NEVER edit `skills.nixos` inline body or `opencode.nix` from this lane
unless the phase task lists them explicitly.
NEVER trigger rebuilds, flake checks, or deploys unless asked.
NEVER use `--no-verify` except for hook-trap containment.
