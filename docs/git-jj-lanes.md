# Git/jj lanes — why jj-in-lane is dead, and the git-only workflow

## Why lanes are detached from jj

The primary tree `/home/inti/my-little-flake` is a colocated jj repo
(`.jj/` + `.git/`, single shared git dir). In a colocated repo, jj's
working copy `@` owns git `HEAD`: `HEAD` is always the `@` commit ref
(`refs/heads/...` is not stable; `HEAD=@-` in effect). Two live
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

1. **New** — `tools/lane new <name>` clones depth-1 `dev` to
   `../my-little-flake-<name>`, checks out `lane/<name>`, and sets
   `core.hooksPath=.githooks` in the lane.
2. **Edit** — edit files in the lane only. No jj, no colocated state.
3. **Commit** — real `git commit` in the lane (or let
   `lane land <name> <path...>` stage exactly those paths and commit).
   `.githooks` (commit-msg subject rules, pre-commit secret block)
   fire only on a real git commit — i.e. in a lane, never via jj.
4. **Land** — `tools/lane land <name> [path...]`:
   - requires `HEAD` attached at `refs/heads/lane/<name>`;
   - `git fetch origin dev`, then requires `origin/dev` to be an
     ancestor of `HEAD` (else: rebase `origin/dev` first, lane-local);
   - if paths are given: `git add -- <paths>` + commit (hooks enforce
     subject/secrets; never bypassed). With no paths and a dirty tree
     it dies with "specify paths" — there is no `commit -a`;
   - `git push origin HEAD:dev` — plain, fast-forward only, never forced.
5. **Status** — `tools/lane status` prints one line per lane sibling:
   branch, attached?, unpushed commits vs `origin/dev`, dirty count.

Depth note: lanes are shallow (`--depth 1`). If a rebase needs more
history, deepen the lane fetch first; never rewrite `dev`.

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

## Recovery

Lane-local only, on your own `lane/<name>` branch:

- reflog / `git reset --soft|mixed HEAD~n` on `lane/<name>` before landing;
- rebase onto a newer `origin/dev` (deepen the shallow fetch if needed);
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
