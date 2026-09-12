#!/usr/bin/env sh
# Install local git hooks for my-little-flake. Idempotent - safe to re-run.
# Run once per clone:  scripts/install-hooks.sh
#
# Rationale: .git/hooks is untracked local state, so this tracked script is the
# source of truth. All git worktrees share the main checkout's gitdir hooks, so
# one install covers every lane. Bypass a single commit with:
#   MY_LITTLE_FLAKE_FMT_SKIP=1 git commit ...
set -eu

HOOK_DIR="$(git rev-parse --git-common-dir)/hooks"
PRE_COMMIT="$HOOK_DIR/pre-commit"

BEGIN='# BEGIN my-little-flake fmt'
END='# END my-little-flake fmt'

read -r -d '' FMT_BLOCK <<'HOOK' || true
# BEGIN my-little-flake fmt
# Managed by scripts/install-hooks.sh - do not edit by hand.
# Auto-format staged Nix files so nobody runs the formatter manually.
if [ -z "${MY_LITTLE_FLAKE_FMT_SKIP:-}" ]; then
  if git diff --cached --name-only --diff-filter=ACM -z -- '*.nix' | grep -qz . 2>/dev/null; then
    if command -v nixfmt >/dev/null 2>&1; then
      git diff --cached --name-only --diff-filter=ACM -z -- '*.nix' | xargs -0 nixfmt --
    else
      nix fmt
    fi
    git diff --cached --name-only --diff-filter=ACM -z -- '*.nix' | xargs -0 git add --
  fi
fi
# END my-little-flake fmt
HOOK

mkdir -p "$HOOK_DIR"

if [ ! -f "$PRE_COMMIT" ]; then
  printf '#!/usr/bin/env sh\n' > "$PRE_COMMIT"
  chmod +x "$PRE_COMMIT"
fi

if grep -qF "$BEGIN" "$PRE_COMMIT"; then
  echo "hook already installed in $PRE_COMMIT"
else
  printf '\n%s\n' "$FMT_BLOCK" >> "$PRE_COMMIT"
  chmod +x "$PRE_COMMIT"
  echo "installed fmt block in $PRE_COMMIT"
fi
