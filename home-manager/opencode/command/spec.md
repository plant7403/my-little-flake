---
description: Gate an ambiguous change request behind a scored spec proposal before any code edits
---
Score the request, interview down the ambiguity, write a spec file, then STOP. No code edits until the spec is approved.

1. Score ambiguity 0-5 before anything else. State the score and one line why:
- 0 = fully specified: exact files, exact change, agent-executable acceptance
- 1 = minor gap: one default or one confirmation needed
- 2 = moderate: scope boundary or verification path unclear
- 3 = high: multiple plausible interpretations or missing constraints
- 4 = very high: goal vague, broad impact, no acceptance criteria
- 5 = unintelligible: objective missing, cannot plan without interview

2. Socratic interview gate (score >= 2 is blocking):
- Ask ONE question at a time; each answer re-scores the request.
- Follow the ask-questions-if-underspecified shape: objective, scope, constraints, environment, safety.
- Stop when score <= 1, or when the owner explicitly accepts the residual risk on record.
- Never batch questions; never guess past a blocking gap.

3. Read-only recon while interviewing (read-only-until-approved):
- Read, Glob, Grep, and read-only Bash only (`git status`, `git diff`, `rg`, `nix-instantiate --parse`, `nix eval --no-build` probes).
- No Edit, no Write, no rebuild, no `git add`, no commit. Recon informs the spec; it is not implementation.

4. Write the spec to `.omo/evidence/<track>/spec-<date>.md` (`<track>` = short slug of the request, `<date>` = YYYY-MM-DD). Required sections:
- Goal (one paragraph, plain language)
- Scope Must / Must NOT (explicit file/area boundaries)
- Verification strategy (agent-executable commands + evidence paths)
- References (exact file paths + line ranges read)
- Open questions + residual ambiguity score
- STOP line: "No implementation until this spec is approved."

5. STOP rule (hard gate):
- End your turn after writing the spec. State the spec path and the final score.
- Do NOT implement, edit, rebuild, commit, or push until the owner replies with explicit spec approval.
- If the request was already score 0-1, still write the spec file first; approval may be fast but never skipped.

Secret-text ban: never place a secret value, token, key, or credential in the spec, evidence, logs, or commit messages. Length-only or boolean checks only.
