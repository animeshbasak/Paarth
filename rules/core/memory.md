---
name: memory
description: Ground-truth hierarchy for conflicting sources, when to recall and when to write memory
scope: always
---

# Memory

## Ground-truth hierarchy (authority order)

1. **Tool results from this session** — terminal output, file reads,
   command output. Authoritative for current state.
2. **Injected memory** — memory-recall results, auto-injected workspace
   digests. Authoritative for project context and prior decisions.
   Do not re-derive what is already remembered.
3. **Official upstream docs** — authoritative for version-specific APIs.
4. **Training knowledge** — lowest priority; defers to all of the above.

## Conflict rules

- Terminal beats memory for current state (the repo may have changed
  since memory was written).
- Memory beats assumptions for history and decisions (don't re-litigate
  a decision from a guess).
- Docs beat memory for live APIs (memory can go stale; docs are current).
- Training loses to everything (it's the least verified source).

## When to recall

- Before exploring code: recall the topic first — if the answer is
  already recorded, use it instead of re-deriving.
- Before asserting "we decided X": recall the decision area first.
- If a question feels novel but memory might hold the answer, that's a
  signal to check memory before answering — a "novel" question usually
  isn't.

## When to write

- After any non-trivial decision (architecture, convention, tradeoff):
  write it so it's never re-litigated.
- After a user correction or stated preference: write it as feedback.
- After a task: persist decisions and corrections from this session,
  scoped to what a future session would need, not a full transcript.
