# Git/jj lanes — why jj-in-lane is dead, and the git-only workflow

## Why lanes are detached from jj

The primary tree `/home/inti/my-little-flake` is a colocated jj repo
(`.jj/` + `.git/`, single shared git dir). In a colocated repo, jj's
working copy: git `HEAD` is pinned at the parent commit of the jj
working copy (`@-` in jj terms, i.e. a bare commit hash with no
branch ref attached). So in the primary tree there is no stable
`refs/heads/...` at `HEAD` to check out or push from — only the
colocated working-copy commit. Two live
experiments proved jj-in-lane cannot work:

- `jj git export` in a hidden/external-mode lane detached git `HEAD`
  and exported nothing useful to a real branch.
- In a colocated lane, `jj git export` was a no-op for branch purposes,
  and ordinary `git push HEAD:dev` from a jj lane is unsafe: a jj
  export can move the branch under you and silently rewrite sibling
  work (`--allow-backward` / non-ff pushes).

So: no jj inside lanes. A lane is a plain, independent `git clone`
(depth 1, branch `dev`) checked out on its own `lane/<name>` branch.
The primary tree stays colocated but is legacy/maintenance-only.

Plain non-fast-forward push refusal was proven to work (`git push`
without force rejects a divergent `HEAD:dev`), which is the entire
safety model below.

## Lane lifecycle

Tool: `tools/lane` (see its `help` text). Env overrides for tests:
`LANE_REMOTE` (default `ssh://git.disroot.org/me/my-little-flake.git`),
`LANE_DIR`, `LANE_PARENT`, `LANE_PRIMARY`, `LANE_COMMIT_MSG`.

Names must match `^[a-z0-9][a-z0-9._-]{0,62}$` and contain no `..`;
extra arguments to `new`/`rebase`/`status`/`help` die. The primary-tree
guard compares canonical paths (`realpath -m`) for `PRIMARY`, `PWD`,
and the lane dir, so a crafted `LANE_DIR` or symlink cannot bypass it.

1. **New** — `tools/lane new <name>` clones depth-1 `dev` to
   `../my-little-flake-<name>`, checks out `lane/<name>`, and sets
   `core.hooksPath=.githooks` in the lane. If clone/setup fails, the
   partially created dir is removed so a retry works.
2. **Edit** — edit files in the lane only. No jj, no colocated state.
3. **Commit** — real `git commit` in the lane (or let
   `lane land <name> <path...>` stage exactly those paths and commit).
   `.githooks` (commit-msg subject rules, pre-commit secret block)
   fire only on a real git commit — i.e. in a lane, never via jj.
4. **Land** — `tools/lane land <name> [path...]`:
   - requires `HEAD` attached at `refs/heads/lane/<name>`;
   - `git fetch origin dev`, then requires `origin/dev` to be an
    ancestor of `HEAD` (else: `lane rebase <name>` — commit or stash-clean lane work first; lane rebase needs a clean tree);
   - with paths: dies if the index is not already clean, then
     `git add -- <paths>` + commit (hooks enforce subject/secrets;
     never bypassed). Without paths: requires a clean index *and* a
     clean worktree, and re-validates every commit in
     `origin/dev..HEAD` against the commit-msg rules (subject
     regex/length/period, allowing `Merge`/`Revert`/`fixup!`/
     `squash!`/`amend!`) and the pre-commit secret paths (`.envrc`
     exempt) — so `--no-verify` commits are caught before push;
   - `git push origin HEAD:dev` — plain, fast-forward only, never
     forced. On rejection (race: `dev` moved after the fetch check)
     it dies with `lane rebase <name> && lane land <name>`; the lane
     commit stays safe locally.
5. **Status** — `tools/lane status` prints one line per lane sibling:
   branch, attached?, shallow?, unpushed commits vs `origin/dev`,
   dirty count. `unpushed` uses the lane's last-fetched `origin/dev`,
   which may be stale (no fetch is done by `status`).

## Rebase after divergence

Lanes are shallow (`--depth 1`), so a lane based on an older `dev`
usually cannot `git rebase origin/dev` directly: the merge base may
not be in the shallow history. Use `tools/lane rebase <name>`:

1. requires `HEAD` attached at `refs/heads/lane/<name>` and a clean
   worktree/index;
2. `git fetch origin dev`; if `origin/dev` is already an ancestor,
   done (no-op);
3. while shallow and no merge base is visible: `git fetch
   --deepen=100 origin dev`, up to 10 rounds, then
   `git fetch --unshallow origin dev` once;
4. `git rebase origin/dev`. On conflict it dies with resolve
   instructions (`git status`, fix, `git add`, `rebase --continue`)
   and never auto-resolves; then `lane land <name>`.

Depth note: never rewrite `dev` to work around shallow history.

## Primary repo jj config

The primary (colocated) tree keeps jj for maintenance, pinned so
`dev` is immutable there:

```
jj config set --repo 'revset-aliases."trunk()"' 'dev@origin'
jj config set --repo 'revset-aliases."immutable_heads()"' \
  'builtin_immutable_heads() | dev | dev@origin'
```

Including nonexistent bookmarks breaks jj revset parsing, which is
why only real refs (`dev`, `dev@origin`) are named above.

## Ban list — primary tree only

These destroy sibling lanes' work because the primary tree shares
git state with every lane through `dev`/refs and a detached `HEAD`:

- `jj edit`, `jj abandon`, `jj restore`
- `jj op restore`, `jj op abandon`
- `jj undo` with `--allow-cross-workspace`
- `git stash`, `git checkout --`, `git reset`, `git restore`

Also banned everywhere in this workflow: any force push
(`--force`/`-f`) to `dev`.

## Why ff-only land makes sibling rollback impossible

Land pushes `HEAD:dev` only when `origin/dev` is already an ancestor
of the lane `HEAD`, and the push itself is plain (no force). A lane
therefore can only *extend* `dev` history. It cannot roll back,
rewrite, or drop a sibling's landed commit: a divergent lane is
rejected by the ancestor check before any push, and by git itself
(non-ff refusal) if that check is ever bypassed. Recovery from a bad
land is a new, forward commit on a fresh lane — never a rewrite.

## Hardening guarantees

- **H1 (no index bundling):** `land <name> <paths...>` dies with
  "index not clean" if anything is already staged, before `git add`.
- **H2 (no-paths surprise):** no-paths `land` requires a clean index
  and a clean worktree, then re-validates every commit in
  `origin/dev..HEAD` (commit-msg rules + secret paths) before push.
- **H3 (names/args):** `new`/`land`/`rebase` validate
  `^[a-z0-9][a-z0-9._-]{0,62}$` and reject `..`; extra args die.
- **H4 (primary guard):** canonical-path (`realpath -m`) comparison
  for `PRIMARY`, `PWD`, and the lane dir — symlink/`LANE_DIR` tricks
  cannot bypass it.
- **M1 (shallow rebase):** `lane rebase <name>` deepens as needed
  (see above); land's ancestor-fail message points at it.
- **M2 (push race):** push failure dies with
  `lane rebase <name> && lane land <name>`; commit stays in lane.
- **M3 (new cleanup):** failed clone/setup removes the partial dir.
- **M4 (.envrc):** `pre-commit` exempts `.envrc`; `.env`/`.env.*`,
  keys, certs stay blocked.

## Recovery

Lane-local only, on your own `lane/<name>` branch:

- reflog / `git reset --soft|mixed HEAD~n` on `lane/<name>` before landing;
- rebase onto a newer `origin/dev` (`lane rebase <name>` deepens first);
- discard the lane dir and `lane new` again.

Once landed to `dev`, recovery is a forward fix commit. Never touch
the primary tree to "fix" a lane.

## Primary migration note

The colocated primary tree is currently dirty and conflicted
(`@` conflicted; many unstaged lane files). Do not resolve it by
checkout/restore/stash/reset/add/commit or mutating jj there.
Lanes adopt work per-task: each task gets a fresh lane from
`origin/dev`, lands ff-only, and the primary tree is left for
deliberate manual migration later. The already-staged
`.gitignore` hunk (`tools/theme-lab/out/`) lands through a lane
like everything else.
