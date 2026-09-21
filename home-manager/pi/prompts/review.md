# Review changed code before handoff

1. `nix_verify` clean on all touched files.
2. No secret values in diff (`git diff` — key names only, values never).
3. Stateful paths landed in a persist block (`environment.persistence` /
   `home.persistence`)? New state dies on rollback otherwise.
4. No second `nix.gc` / `system.autoUpgrade` block; no CPU/mem caps on builders.
5. `bd` issue updated (close with reason, or comment progress).
6. Report: what changed, where, verification output. Pre-existing breakage
   stays untouched unless asked.
