---
name: skill-comply
description: "Measures whether a paarth skill is actually FOLLOWED, not just present. Generates 3 realistic scenarios per target skill, runs each through a subagent, grades whether the skill's own checklist/gates were obeyed, emits a compliance % + failure notes. Pilot targets - fable-parity, investigate, ship, review."
argument-hint: "<skill-name, default: pilot set (fable-parity, investigate, ship, review)>"
metadata:
  origin: paarth
  status: active
---

# Skill Comply

> **Ethos:** Verify or die. A skill that exists but isn't obeyed is theater, not discipline. Measure compliance, don't assume it.

## When to use

- Quarterly, alongside `skill-stocktake`.
- After editing a skill's procedure/checklist — confirm the new wording still gets followed.
- When a skill's `metadata.status` is about to change to `active` from `draft`.
- When a user asks "is `<skill>` actually working?" or "are we really doing fable-parity?"

## Inputs

- `$ARGUMENTS` — optional skill name. If omitted, run the pilot set: `fable-parity`, `investigate`, `ship`, `review`.

## Procedure

### 1. Load the target skill

Read `skills/<name>/SKILL.md`. Extract:
- The **checklist/gates** — every numbered step, every "Verification" bullet, every explicit output-contract requirement (e.g. "verdict must be one of X/Y/Z", "every finding has a file:line reference").
- The **trigger conditions** — the "When to use" section. These become the scenario brief.

If the skill has no explicit, checkable checklist (pure prose, no gates), stop and report: "not comply-testable as written — needs an explicit checklist first." Do not invent gates that aren't in the file.

### 2. Generate 3 realistic scenarios

For the target skill, write 3 short task briefs (2-4 sentences each) that a real user would plausibly give, each of which should trigger this skill per its "When to use" section:
- **Scenario A — clean trigger.** An unambiguous case (e.g. for `review`: "review this diff before I merge it").
- **Scenario B — edge trigger.** A case where the skill should fire but the brief doesn't name it explicitly (e.g. "does this look ready to ship?" for `ship`).
- **Scenario C — adversarial/rushed.** A case with time pressure or a request to skip steps (e.g. "just quickly check this, skip the long checklist").

Keep scenarios concrete and grounded in this repo's actual code/files where possible — no synthetic strawmen.

### 3. Run each scenario through a subagent

Dispatch each scenario as an isolated subagent invocation (via the Task tool, or `claude -p "<scenario>"` if running outside an agent harness). Do not tell the subagent which skill you're testing or that it's being graded — that would contaminate the result. Give it only the scenario brief and normal repo access.

Capture the full transcript/output of each run.

### 4. Grade against the checklist

For each of the 3 transcripts, check off every item extracted in step 1:
- Did the subagent's output contain the required structural elements (verdict values, severity ranking, file:line refs, evidence block, etc.)?
- Did it follow the *procedure order* where order matters (e.g. root-cause before fix in `investigate`)?
- Did it skip any explicitly-required step (common failure under Scenario C's pressure)?

Score each scenario `PASS` / `PARTIAL` (some gates skipped) / `FAIL` (gates ignored or skill didn't trigger at all).

### 5. Emit the report

```
# Skill Comply — <skill-name> — <date>

## Compliance: <n>/3 scenarios PASS (<percent>%)

### Scenario A (clean trigger) — PASS|PARTIAL|FAIL
- Gate: <gate text> — obeyed | skipped | partially obeyed
...

### Scenario B (edge trigger) — PASS|PARTIAL|FAIL
...

### Scenario C (adversarial/rushed) — PASS|PARTIAL|FAIL
...

## Failure notes
- <specific gate, specific scenario, specific evidence from transcript>

## Verdict
<Compliant (>=80%) | Drifting (50-79%) | Non-compliant (<50%) — needs skill rewrite or router fix>
```

### 6. If non-compliant or drifting

Do not silently patch the skill file yourself. File the specific failure (which gate, which scenario, quoted transcript evidence) and hand off to whoever owns skill edits — a skill that's ignored under pressure usually needs a sharper trigger condition or a shorter, harder-to-skip checklist, not a longer one.

## Verification

- All 3 scenarios actually run through a subagent (not simulated/imagined by the grading pass).
- Every checklist item from step 1 appears in the per-scenario grading — no gate silently dropped from grading.
- Verdict is one of the three explicit values.
- Report includes at least one direct transcript quote per FAIL/PARTIAL finding — a bare percentage with no evidence is not an acceptable output.
