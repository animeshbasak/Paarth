---
name: auto-fallback
description: Cost-aware routing brain — switch from Anthropic API to a free local model when the user is approaching plan limits, hitting 429 bursts, or asks to "save anthropic" / "switch local" / "rate limit" / "approaching limit". Auto-fires on complexity=trivial when budget is tight. Picks the right Ollama / LM Studio / llama.cpp model for the task complexity, runs a 3-step canary first, and switches via `paarth-switch`. State lives in `~/.paarth/`.
triggers:
  - "rate limit"
  - "approaching limit"
  - "switch local"
  - "save anthropic"
  - "local model"
  - "free claude"
  - "429"
  - "complexity=trivial"
metadata:
  origin: paarth
  status: active
---

# auto-fallback

The cost-aware routing brain. Decides when to flip Claude Code from Anthropic API to a local model running behind the free-claude-code proxy on `http://localhost:18082`.

## Inputs

1. **Latest classifier output** — `meta.complexity` ∈ {trivial, moderate, complex}
   from `paarth-classify <task>`.
2. **Budget signal** — `paarth-cost today --json`
   - `pct_of_plan` — fraction of plan limit consumed (0..1)
   - `time_to_5h_reset_minutes` — minutes until rolling 5h limit resets
   - `recent_429_count_60s` — number of 429s in the last 60 seconds
3. **Available local models** — `paarth-switch list` (auto-refreshes if stale)
4. **Auto flag** — `~/.paarth/auto-fallback.flag` ("on" or "off")

## Decision Tree

```
complexity == "trivial"
  → suggest qwen2.5-coder:7b (Ollama)

complexity == "moderate"
  → suggest qwen3-coder:next

complexity == "complex" AND pct_of_plan > 0.80
  → KEEP Anthropic, warn user
    "complexity=complex; local models will degrade quality. burning Anthropic budget instead."
    Offer manual switch.

time_to_5h_reset_minutes < 30  AND complexity != "complex"
  → suggest local for moderate/trivial

recent_429_count_60s >= 3
  → switch immediately, prompt user to confirm
    (NOT auto unless `auto on`)
```

## Procedure

1. Read latest classifier output — pull `meta.complexity`.
2. Run `paarth-cost today --json` — parse budget signals.
3. Apply the decision tree above to pick a candidate model (or NONE).
4. If a local model is suggested:
   a. Show menu of available models from `paarth-switch list`.
   b. User picks one (or accepts the suggested default).
   c. Run `paarth-switch canary <model> --depth=3`.
   d. **On canary pass** → `paarth-switch to <model>`; tell user to restart Claude Code.
   e. **On canary fail** → freeze. Prompt:
      - "try a different model"
      - "wait — keep Anthropic, retry in N minutes"
      - "accept Anthropic limits — proceed at reduced rate"
      Do NOT auto-revert.
5. If `auto-fallback.flag == on` AND no in-flight tool calls, the limit-watch hook
   may invoke this skill non-interactively; in that mode it must still confirm
   before flipping (pre-canary). Default behavior: require confirmation.

## Costs locked in

| complexity  | budget | action                                        |
|-------------|--------|-----------------------------------------------|
| trivial     | any    | local (`qwen2.5-coder:7b`)                    |
| moderate    | <80%   | Anthropic (Sonnet/Haiku)                      |
| moderate    | >80%   | local (`qwen3-coder:next`)                    |
| complex     | <80%   | Anthropic (Opus/Sonnet)                       |
| complex     | >80%   | KEEP Anthropic + warn — let user override     |
| any         | 429×3  | switch immediately + confirm                  |

## 3-tier router (formal model)

Distilled from `references/ruflo/v3/@claude-flow/integration/src/multi-model-router.ts`
and `references/codeburn/src/models.ts`. Each Claude Code task goes through
exactly one tier. Tiers escalate; they do **not** fall through automatically —
the brain commits before issuing the call.

| tier | latency | cost / call | examples                                                  | maps to                                    |
|------|---------|-------------|-----------------------------------------------------------|--------------------------------------------|
| 1    | < 1 ms  | $0          | classify task, format JSON, regex extract, route lookup  | paarth-classify, local WASM, awk/jq    |
| 2    | ~ 500 ms| ~ $0.0002   | one-shot questions, small edits, doc lookups, simple chat | Haiku 4.5, qwen2.5-coder:7b, llama3.1:8b   |
| 3    | 2-5 s   | $0.003-0.015| multi-step reasoning, large refactors, plans, debugging   | Sonnet 4.6, Opus 4.7, qwen3-coder:next     |

### Tier-selection inputs (in order)

1. **`meta.complexity` from classifier** — `trivial → 1 or 2`, `moderate → 2`, `complex → 3`.
2. **Budget pressure** — `pct_of_plan > 0.80` shifts a tier down (3→2, 2→1).
3. **Backend mode** — `local-only` skips tier 3.
4. **User override** — `/paarth-switch to <model>` pins a tier.

### Tier escalation rule

> Once a task starts on tier *N*, it stays on *N*. If the agent finds the model
> can't complete the task (refuses, loops, returns malformed), the agent
> returns control to the brain with `escalate=true` and the brain commits to
> tier *N+1* on the *next* call only. No silent retry on a different model;
> every flip is logged in `routes.jsonl` with `escalation: true`.

### Why no auto-tier-3 fallback

Falling through tiers silently is how cost spirals start. The 3-tier model is
explicit because the previous "always use the best available" default cost more
in dropped quality (mid-task model swap) than the modest tier-1 errors it
prevented.

## Recovery

- If switching breaks Claude Code → `paarth-switch back` restores Anthropic.
- Backed-up `ANTHROPIC_API_KEY` lives at `~/.paarth/anthropic-key.bak`.

## In-Anthropic tier shift (Wave 1)

In addition to swapping the *backend* (Anthropic ↔ local), the auto-fallback skill now honors **in-tier downgrades** within Anthropic when the cost-tracker drops `~/.paarth/auto-downgrade.flag`.

### Trigger

`bin/paarth-cost-alerts` writes `~/.paarth/auto-downgrade.flag` containing a single token (e.g. `sonnet` or `haiku`) when daily spend crosses the budget's `auto_downgrade.at` threshold (default 0.9).

### Action when flag present

1. Read the flag file: `cat ~/.paarth/auto-downgrade.flag`.
2. If the current model is **higher tier** than the flag target (Opus → Sonnet, or Sonnet → Haiku), recommend or auto-perform the in-tier shift.
3. Announce the shift (`Backend: anthropic:<old-tier> → anthropic:<new-tier>  Reason: budget at 90%`).
4. The flag is cleared automatically by `paarth-cost-alerts` when usage drops below the threshold (e.g. after the 5h reset window).

### Precedence with other guards

When multiple shift signals fire simultaneously, apply in order: **budget > rate-limit > preference**. Budget downgrade beats a user preference for Opus; rate-limit (429) override beats both for the duration of the rate window.

## Notes

- All state under `~/.paarth/`, never `~/.claude/`.
- Free-claude-code proxy port is **18082** (not 8082).
- Auto-switch defaults OFF; opt-in for unattended use only.
- Canary is mandatory before any switch — never skip.
