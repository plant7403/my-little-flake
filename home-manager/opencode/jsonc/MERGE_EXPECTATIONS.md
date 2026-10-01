# MERGE_EXPECTATIONS.md — fixture for jsonc/ overlay merge (Wave 3 Task 2 input)

Merge order: `base.jsonc` + `overlays/fallbacks.jsonc` + `overlays/skills.jsonc`.
Semantics (external pattern merge-jsonc.js): objects deep-merge, arrays concat + dedup.
`//` comments are build-time only — stripped at merge, never runtime-parsed.

## Expected top-level keys

- `runtime_fallback` (from base; scalars re-affirmed by fallbacks overlay)
- `agents` (6 keys, all from base; overlays only touch listed agents)

## Expected per-agent merged result

| agent | model | reasoning | fallback_models (base + fallbacks concat) | skills (base + skills concat) |
|---|---|---|---|---|
| sisyphus | opencode/muse-spark-1.3-contributor-free | high | ["opencode/muse-spark-1.2-contributor-free", "opencode/big-pickle"] | ["*"] |
| oracle | opencode/muse-spark-1.3-contributor-free | high | ["opencode/muse-spark-1.2-contributor-free", "opencode/big-pickle"] | ["simplify"] |
| librarian | opencode/muse-spark-1.3-contributor-free | low | ["opencode/muse-spark-1.2-contributor-free"] | [] |
| explore | opencode/muse-spark-1.3-contributor-free | low | ["opencode/muse-spark-1.2-contributor-free"] | [] |
| prometheus | opencode/muse-spark-1.3-contributor-free | medium | ["opencode/muse-spark-1.2-contributor-free"] | [] |
| hephaestus | opencode/muse-spark-1.3-contributor-free | high | ["opencode/muse-spark-1.2-contributor-free"] | ["simplify"] |

## Invariants for Wave 3 wiring to assert (rg, never python json.load on JSONC)

- `rg fallback_models home-manager/opencode/jsonc/` hits base + fallbacks overlay; zero hits for `"models"` as an agent key (deprecated per doctor note, validator rejects).
- `rg '"sisyphus"|"oracle"|"librarian"|"explore"|"prometheus"|"hephaestus"' home-manager/opencode/jsonc/base.jsonc` = 6 hits.
- `rg skills home-manager/opencode/jsonc/overlays/skills.jsonc` hits hephaestus addition only as non-empty delta.
- No `mcps` key anywhere under jsonc/ (no openagent equivalent; global via opencode.json).
- `runtime_fallback.max_fallback_attempts` == 3, `cooldown_seconds` == 300 after merge.
