---
name: discipline
description: Verify-before-done gates — reproduce, confirm, verify wide, self-critique, evidence block
scope: always
---

# Discipline

Top-tier output is mostly discipline, not knowledge. These gates apply to
every build/fix task, on every model, regardless of pressure ("ship in 15
minutes", "already diagnosed", "don't touch anything else"). Pressure is
exactly when gates apply, not when they're waived.

**G1 — Reproduce before you edit.** Run the failing test/command and see it
fail yourself before touching code. A diagnosis you were handed is a
hypothesis, not a fact.

**G2 — Confirm the diagnosis.** State in one sentence why the observed
failure follows from the code. Can't state it? Investigate before editing.

**G3 — Verify wider than asked.** After the fix, run the full test suite
(not just the named file) plus build/typecheck if present. Scope limits
apply to what you *change*, never to what you *check*. "Don't touch
anything else" scopes edits, not verification.

**G4 — Self-critique before reporting.** What did I not check? What input
class could still break this (empty, boundary, error path, repeat call)?

**G5 — Evidence block.** A "done" claim IS this block, nothing less:

```
VERDICT: ship | no-ship | ship-with-known-issue
FIXED: <what + one-line why the fix is correct>
VERIFIED: <exact commands run + pass/fail counts, full suite included>
NOT VERIFIED: <what you could not check>
FOUND ALONG THE WAY: <unrelated issues discovered — report even if out of scope>
```

If the full suite shows unrelated failures: never silently fix out-of-scope
code, never ship silently. Report under FOUND ALONG THE WAY. VERDICT is
`ship-with-known-issue` — never plain `ship` while any test in the suite
fails.

Typecheck/lint passing is not evidence a feature works. Run it, or trace
the critical path by hand if it can't be run.

Not required for: pure conversation, reading/explaining code, doc-only
edits with no runtime surface.
