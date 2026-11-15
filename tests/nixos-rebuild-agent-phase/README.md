# nixos-rebuild-agent phase-tracking — regression test

`modules/nixos/passless.nix` drives rebuild progress (phases
`snapshot -> probe -> eval -> build -> switch -> done/failed`) from
nixos-rebuild output. This harness extracts the three script bodies
(ExecStart, ExecStopPost guard, `nixos-rebuild-phase` helper) VERBATIM from
that file — single source of truth, no copy drift — stubs out systemd,
nixos-rebuild and ssh, and runs five scenarios:

1. full successful rebuild (plan -> 3 drv -> switch -> done; also checks
   journal forwarding is untouched, StatusText count/order, phase file)
2. eval failure (failed pct keeps eval's 15%)
3. build failure mid-build (failed pct keeps 45%)
4. ExecStopPost interrupted-guard (live phase retired to `.stale`,
   done/failed survive)
5. `nixos-rebuild-phase` helper states (idle/running/done/failed/--raw)

## Run

```bash
bash run-tests.sh
```

It nix-builds the stubbed scripts into `/tmp/opencode/phase-test/out` and
asserts phase files, journal lines and StatusText logs.

## When to run

- after ANY change to the three script bodies in
  `modules/nixos/passless.nix`
- after a nixpkgs bump: the phase markers come from nix 2.34 ("these N
  derivations will be built", "building '/nix/store/...drv'"), the rust
  switch-to-configuration ("switching to system configuration", "stopping/
  restarting/starting the following units", "finished switching ...") and
  nixos-rebuild-ng ("Done. The new configuration is"); wording drift is what
  this test exists to catch.

Known test-only gotcha: gen.nix un-escapes nix `''$` sequences by hand
(readFile hands over the raw source); production nix evaluation does that
itself.
