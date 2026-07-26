---
name: skill-stocktake
description: "Quarterly audit of the whole skill corpus — frontmatter quality (via bin/paarth-validate if present), dead cross-references between skills, overlap/duplication, and staleness vs live usage. Two modes - Quick Scan (fast, mechanical) and Full Stocktake (mechanical + judgment pass)."
argument-hint: "<quick|full, default: quick>"
metadata:
  origin: paarth
  status: active
---

# Skill Stocktake

> **Ethos:** Verify or die. A skill roster that nobody re-reads rots silently — dead references, drifted descriptions, and quiet duplicates accumulate faster than anyone notices.

## When to use

- Quarterly, scheduled (pair with `skill-comply`).
- Before a major release/rebrand, to confirm the roster README/catalog matches disk.
- When a new skill is proposed and you suspect it overlaps an existing one.
- When `skill-comply` reports a skill as non-comply-testable (missing checklist) — stocktake catches this at scale.

## Inputs

- `$ARGUMENTS` — `quick` (default) or `full`.

## Mode 1 — Quick Scan (mechanical, minutes)

1. **Enumerate.** `ls skills/` — every directory with a `SKILL.md`. Count them; compare against the count in `README.md` / `skills/paarth/SKILL.md` roster. Flag drift.
2. **Frontmatter quality.** If `bin/paarth-validate` exists in this repo, run it and use its output directly. If it does not exist yet, do the check by hand for each `SKILL.md`:
   - YAML frontmatter parses (no tab/space or quoting errors).
   - Has `name`, `description`, and (if this skill was touched under the Phase 5 provenance backfill) `metadata.origin` + `metadata.status`.
   - `description` is a single inline scalar, not a multi-line block — long descriptions belong in the body, not the frontmatter.
   - `status` is one of `active` | `deprecated` | `draft`.
3. **Dead cross-references.** `grep -rn 'skills/[a-z-]*' skills/*/SKILL.md` (and any `See also:` / backtick-skill-name mentions) — for each referenced skill name, confirm `skills/<name>/SKILL.md` exists. List every reference to a skill that doesn't exist on disk.
4. **Report.** A flat list: roster drift (yes/no + count), frontmatter failures (file + reason), dead references (file → missing target). No judgment calls in this mode — everything here is a grep/parse result, not an opinion.

## Mode 2 — Full Stocktake (quarterly, adds judgment)

Run Quick Scan first, then:

5. **Overlap/duplication pass.** For every pair of skills whose `description` fields share more than ~40% of their trigger vocabulary (skim by eye, not fuzzy-matching tooling — this needs judgment), read both `SKILL.md` bodies and decide: distinct enough to keep both / one should defer to the other via pointer / one should be deprecated (see `docs/DEPRECATION.md`).
6. **Staleness vs. live usage.** For each skill, check:
   - Does it reference tools/paths/APIs that still exist in this repo? (Cross-check against `bin/`, `hooks/`, current `package.json`.)
   - Has it been referenced in any of the last N sessions' `~/.paarth/` logs / `paarth-metrics` output, if available? A skill with zero real-world invocations in a quarter is a staleness candidate, not an automatic deprecation.
   - Does its "When to use" section still match how the router (`skills/paarth/brain/rules.yaml`) actually routes to it?
7. **Provenance sanity.** Spot-check `metadata.origin` values are plausible (a skill clearly ported from `superpowers` shouldn't be tagged `origin: paarth`).
8. **Recommendations.** For every finding from 5-7, propose exactly one action: `keep as-is` / `merge into <other-skill>` / `deprecate per docs/DEPRECATION.md` / `fix frontmatter` / `fix dead reference`. No finding without a recommendation.

## Output

```
# Skill Stocktake — <quick|full> — <date>

## Roster
- Skills on disk: <n> · README count: <n> · Drift: yes/no

## Frontmatter failures
- <file>: <reason>

## Dead cross-references
- <file> references `skills/<missing>` — not found

## Overlap findings (full mode only)
- <skill-a> / <skill-b>: <verdict + recommendation>

## Staleness findings (full mode only)
- <skill>: <evidence> → <recommendation>

## Action list
- [ ] <one line per recommendation, owner-ready>
```

## Verification

- Skill count on disk actually counted (`ls skills/ | wc -l` or equivalent), not estimated.
- Every dead cross-reference claim is confirmed by a failed file existence check, not a guess.
- Full mode: every overlap/staleness finding carries exactly one recommendation from the fixed vocabulary in step 8.
- Report distinguishes mechanical findings (Quick Scan) from judgment findings (Full Stocktake) — never blur the two.
