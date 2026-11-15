#!/usr/bin/env bash
# Regression harness for the nixos-rebuild-agent phase-tracking scripts.
# Builds the stubbed scripts from gen.nix (bodies extracted verbatim from
# modules/nixos/passless.nix) and runs five scenarios. No real rebuild,
# no real systemd, no network. See README.md next to this file.
set -u
T=/tmp/opencode/phase-test
OUT=$T/out
BIN=$T/bin
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
mkdir -p "$T" "$OUT" "$BIN"
export PATH="$BIN:/run/current-system/sw/bin:/usr/bin:/bin"
# Deterministic git: global/system configs must not inject rebuild.ref.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

echo "=== build stubbed scripts ==="
rm -rf "$OUT"
nix build --impure --no-link --expr "(import \"$HERE/gen.nix\").agent" \
  --out-link "$OUT/agent" || exit 1
nix build --impure --no-link --expr "(import \"$HERE/gen.nix\").stop" \
  --out-link "$OUT/stop" || exit 1
nix build --impure --no-link --expr "(import \"$HERE/gen.nix\").helper" \
  --out-link "$OUT/helper" || exit 1

# ssh stub: probe always fails -> deterministic local-build branch
cat > "$BIN/ssh" <<'EOF'
#!/usr/bin/env bash
echo "ssh-stub: connection refused"
exit 255
EOF
chmod +x "$BIN/ssh"

FAIL=0
ok() { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; FAIL=1; }
check() { # desc pattern file
  if grep -Fq -- "$2" "$3" 2>/dev/null; then ok "$1"; else bad "$1 (missing: $2)"; fi
}
check_not() { # desc pattern file
  if grep -Fq -- "$2" "$3" 2>/dev/null; then bad "$1 (unexpected: $2)"; else ok "$1"; fi
}

echo "=== syntax check ==="
bash -n "$OUT/agent" && ok "agent bash -n" || bad "agent bash -n"
bash -n "$OUT/stop" && ok "stop bash -n" || bad "stop bash -n"
bash -n "$OUT/helper/bin/nixos-rebuild-phase" && ok "helper bash -n" || bad "helper bash -n"

echo "=== scenario 1: full successful rebuild ==="
rm -rf "$T/state1" "$T/j1.log" "$T/n1.log"
SCENARIO=full TEST_RC=0 NOTIFY_LOG=$T/n1.log REBUILD_PHASE_DIR=$T/state1 \
  "$OUT/agent" > "$T/j1.log" 2>&1
rc1=$?
[ "$rc1" -eq 0 ] && ok "s1 script rc=0" || bad "s1 script rc=$rc1"
check "s1 file final done" "phase=done pct=100" "$T/state1/phase"
check "s1 file detail total" "detail=ok (total " "$T/state1/phase"
check "s1 journal snapshot" "rebuild phase: snapshot (4%) | agent started" "$T/j1.log"
check "s1 dirty branch" "rebuild.ref unset: deploying dirty working tree" "$T/j1.log"
check "s1 probe phase" "rebuild phase: probe (8%) | probing remote builder" "$T/j1.log"
check "s1 builder local" "builder unreachable (tailscale + cloudflare): building locally" "$T/j1.log"
check "s1 eval phase" "rebuild phase: eval (15%) | nix eval + build started" "$T/j1.log"
check "s1 build plan" "rebuild phase: build (25%) | 3 drv queued" "$T/j1.log"
check "s1 build 1/3" "rebuild phase: build (45%) | hello-2.12 (1/3)" "$T/j1.log"
check "s1 build 2/3" "rebuild phase: build (65%) | coreutils-9.11 (2/3)" "$T/j1.log"
check "s1 build 3/3" "rebuild phase: build (85%) | rustc-1.0 (3/3)" "$T/j1.log"
check "s1 switch activation" "rebuild phase: switch (90%) | activation" "$T/j1.log"
check "s1 switch stopping" "rebuild phase: switch (92%) | stopping units" "$T/j1.log"
check "s1 switch restarting" "rebuild phase: switch (94%) | restarting units" "$T/j1.log"
check "s1 switch starting" "rebuild phase: switch (96%) | starting units" "$T/j1.log"
check "s1 switch finished" "rebuild phase: switch (98%) | switched" "$T/j1.log"
check "s1 classifier done" "rebuild phase: done (100%) | switched" "$T/j1.log"
check "s1 final done" "rebuild phase: done (100%) | ok (total" "$T/j1.log"
check_not "s1 no failed phase" "rebuild phase: failed" "$T/j1.log"
check "s1 forwarded plan list" "  /nix/store/abc-hello-2.12.drv" "$T/j1.log"
check "s1 forwarded build log" "cargo build log line" "$T/j1.log"
check "s1 forwarded units started" "the following new units were started: bar.service" "$T/j1.log"
check "s1 Done+path merged one line" "Done. The new configuration is /nix/store/new-system" "$T/j1.log"
check "s1 StatusText eval" "--status=rebuild: eval (15%) | nix eval + build started" "$T/n1.log"
check "s1 StatusText final" "--status=rebuild: done (100%) | ok (total" "$T/n1.log"
n_status=$(grep -c '^--status=rebuild: ' "$T/n1.log" || true)
[ "$n_status" -eq 14 ] && ok "s1 StatusText count=14" || bad "s1 StatusText count=$n_status (expect 14)"
# ordering: phase markers must be monotonically increasing in the journal
prev=0
for pat in \
  "rebuild phase: snapshot (4%)" \
  "rebuild phase: probe (8%)" \
  "rebuild phase: eval (15%)" \
  "rebuild phase: build (25%)" \
  "rebuild phase: build (45%)" \
  "rebuild phase: build (65%)" \
  "rebuild phase: build (85%)" \
  "rebuild phase: switch (90%)" \
  "rebuild phase: switch (92%)" \
  "rebuild phase: switch (94%)" \
  "rebuild phase: switch (96%)" \
  "rebuild phase: switch (98%)" \
  "rebuild phase: done (100%)"; do
  ln=$(grep -nF -- "$pat" "$T/j1.log" | head -1 | cut -d: -f1)
  if [ -z "$ln" ]; then bad "s1 order: missing '$pat'"; continue; fi
  if [ "$ln" -lt "$prev" ]; then bad "s1 order: '$pat' out of order"; fi
  prev=$ln
done
ok "s1 phase ordering monotonic"

echo "=== scenario 2: eval failure ==="
rm -rf "$T/state2" "$T/j2.log"
SCENARIO=evalfail TEST_RC=3 REBUILD_PHASE_DIR=$T/state2 "$OUT/agent" > "$T/j2.log" 2>&1
rc2=$?
[ "$rc2" -eq 3 ] && ok "s2 script rc=3" || bad "s2 script rc=$rc2"
check "s2 FAILED line" "rebuild FAILED (exit 3)" "$T/j2.log"
check "s2 file failed keeps eval pct" "phase=failed pct=15" "$T/state2/phase"
check "s2 file detail exit" "detail=exit 3 (total " "$T/state2/phase"
check_not "s2 never switched" "rebuild phase: switch" "$T/j2.log"

echo "=== scenario 3: build failure mid-build ==="
rm -rf "$T/state3" "$T/j3.log"
SCENARIO=buildfail TEST_RC=2 REBUILD_PHASE_DIR=$T/state3 "$OUT/agent" > "$T/j3.log" 2>&1
rc3=$?
[ "$rc3" -eq 2 ] && ok "s3 script rc=2" || bad "s3 script rc=$rc3"
check "s3 file failed keeps build pct" "phase=failed pct=45" "$T/state3/phase"
check "s3 file detail exit" "detail=exit 2 (total " "$T/state3/phase"

echo "=== scenario 4: ExecStopPost interrupted-guard ==="
rm -rf "$T/state4"; mkdir -p "$T/state4"
printf 'phase=build pct=45 started=1 at=2 detail=x\n' > "$T/state4/phase"
REBUILD_PHASE_DIR=$T/state4 "$OUT/stop"
[ ! -f "$T/state4/phase" ] && [ -f "$T/state4/phase.stale" ] \
  && ok "s4 live phase retired to .stale" || bad "s4 live phase retire"
printf 'phase=done pct=100 started=1 at=2 detail=ok (total 1m)\n' > "$T/state4/phase"
REBUILD_PHASE_DIR=$T/state4 "$OUT/stop"
[ -f "$T/state4/phase" ] && ok "s4 done survives stop" || bad "s4 done survives stop"
printf 'phase=failed pct=45 started=1 at=2 detail=exit 1\n' > "$T/state4/phase"
REBUILD_PHASE_DIR=$T/state4 "$OUT/stop"
[ -f "$T/state4/phase" ] && ok "s4 failed survives stop" || bad "s4 failed survives stop"
REBUILD_PHASE_DIR=$T/state4 "$OUT/stop" # no file at all
ok "s4 no-file stop no-op"

echo "=== scenario 5: nixos-rebuild-phase helper ==="
HELPER="$OUT/helper/bin/nixos-rebuild-phase"
rm -rf "$T/state5"; mkdir -p "$T/state5"
out5=$(REBUILD_PHASE_DIR=$T/state5 "$HELPER" 2>&1)
[ "$out5" = "idle (no rebuild since last boot)" ] && ok "s5 idle text" || bad "s5 idle text: $out5"
REBUILD_PHASE_DIR=$T/state5 "$HELPER" > /dev/null 2>&1
[ $? -eq 1 ] && ok "s5 idle rc=1" || bad "s5 idle rc"
now=$(date +%s)
printf 'phase=build pct=42 started=%s at=%s detail=hello-2.12 (1/3)\n' $((now - 253)) "$now" > "$T/state5/phase"
raw5=$(REBUILD_PHASE_DIR=$T/state5 "$HELPER" --raw)
[ "$raw5" = "$(cat "$T/state5/phase")" ] && ok "s5 --raw passthrough" || bad "s5 --raw: $raw5"
out5=$(REBUILD_PHASE_DIR=$T/state5 "$HELPER")
[ "$out5" = "build 42% (hello-2.12 (1/3); running 4m13s)" ] && ok "s5 running detail" || bad "s5 running: $out5"
printf 'phase=done pct=100 started=%s at=%s detail=ok (total 12m34s)\n' "$now" "$now" > "$T/state5/phase"
out5=$(REBUILD_PHASE_DIR=$T/state5 "$HELPER")
[ "$out5" = "done 100% (ok (total 12m34s))" ] && ok "s5 done detail" || bad "s5 done: $out5"
printf 'phase=failed pct=45 started=%s at=%s detail=exit 2 (total 3m00s)\n' "$now" "$now" > "$T/state5/phase"
out5=$(REBUILD_PHASE_DIR=$T/state5 "$HELPER")
[ "$out5" = "failed 45% (exit 2 (total 3m00s))" ] && ok "s5 failed detail" || bad "s5 failed: $out5"

echo
if [ "$FAIL" -eq 0 ]; then
  echo "ALL TESTS PASSED"
else
  echo "SOME TESTS FAILED"
  exit 1
fi
