---
name: omni-route
description: Use when the current Claude Code session is running on PAARTH's omni backend (OmniRoute local gateway) — detect it, read paarth-omni status/doctor output, diagnose gateway-down/alias-shadowed/misrouted/restart-capped symptoms, and apply the required BACKEND line in evidence blocks. Triggers on "omni backend", "OmniRoute", "paarth-omni status", "gateway down", "alias shadowed", "restart capped", "paarth-omni doctor".
argument-hint: "[status | doctor | diagnose <symptom>]"
metadata:
  origin: paarth
  status: active
---

# omni-route

> OmniRoute is a local LLM gateway PAARTH can route Claude Code through instead of Anthropic direct. It is not a stronger backend — treat every omni session with the same discipline as any non-top-tier model, per skills/paarth/SKILL.md's model-tier table.

## When to use

- The session env has `PAARTH_BACKEND=omni` (I11), or `paarth-switch status` / `paarth-omni status` reports `mode: omni`.
- Diagnosing OmniRoute-specific symptoms: gateway down, alias shadowed/misrouted, restart-capped, degraded spend/statusline.
- Before declaring any build/fix task done while on omni backend — the evidence block needs the `BACKEND:` line (§6 below).

## 1. Detect omni backend

```bash
[ "$PAARTH_BACKEND" = "omni" ] && echo "on omni"
paarth-omni status 2>/dev/null | head -1     # "mode:            omni"
paarth-switch status 2>/dev/null | awk '/^mode:/ {print $2}'   # "omni"
```

`PAARTH_BACKEND=omni` is set once, at launch, by `paarth-code` (I11) — check it first, it's free (no subprocess). Fall back to `paarth-omni status` / `paarth-switch status` when the env var isn't set (e.g. a subagent that doesn't inherit the launcher's environment).

## 2. What omni backend means practically

- **Weakest-link discipline.** Treat this exactly like tier B (sonnet) per `skills/paarth/SKILL.md`'s model-tier table and per-tier dials — regardless of which underlying model OmniRoute actually routed the request to (L0 subscription down through L3 local Ollama). Never assume it's a top-tier model just because the alias resolved somewhere in the ladder this time.
- **Always load `fable-parity`** on build/fix/refactor chains, same as any non-S tier — no exception for omni.
- **The alias is what you talk to, not the model.** Claude Code always sees `ANTHROPIC_MODEL=paarth-active`; the concrete model behind that alias can change silently (dev/cheap flip via `paarth-omni combo`, or ladder fallback from L0 to L1/L2/L3) — this is by design (HLD-omniroute.md §2 G2 passed), not a bug. "Which model actually answered this message" is not something you can assume from context; if it matters, read `paarth-omni status`'s `selection:` line.

## 3. Reading `paarth-omni status` / `doctor`

`paarth-omni status` field-by-field:

| Field | Meaning |
|---|---|
| `mode:` | always `omni` when this command is reachable at all |
| `gateway:` | `UP` / `DOWN` / `FORCE-STOPPED (shutdown marker present)` |
| `selection:` | `alias paarth-active -> desired_route=dev\|cheap` — the live resolution |
| `mapping_id:` / `dev_combo_id:` / `cheap_combo_id:` | provisioning identifiers, `not provisioned` if `paarth-omni up` hasn't run yet |
| `live_sessions:` | count of currently-registered omni sessions (GC'd on read) |
| `supervisor:` | `running (pid=N)` / `STALE LEASE (...)` / `not running` |
| `restart_cap:` | `N/cap in last hour` or `REACHED (...) — next_retry_at=<ts>` (only shown if a restart log exists) |
| `spend_today:` | always `unavailable` — see §5, this is correct |
| `last_served:` | always `unavailable` — not implemented this slice |

`paarth-omni doctor` runs a checklist (security overrides, file permissions, version pin, supervisor lease identity, alias resolution + combo eligibility + policy via `ensure-ready.sh`, Ollama L3 floor) and prints one `✓ label` / `✗ label` line per check; exit code is the failure count. It distinguishes two different resolver-path failures — do not conflate them:
- `alias_shadowed` — a different, higher-priority `model_combo_mappings` row matches `paarth-active` before ours does.
- `alias_misrouted` — our own row resolves, but its `comboId` doesn't match `route-state.json`'s expected `desired_route`.

## 4. Common failure symptoms and what to do

**Gateway down.** Statusline shows `down`; `paarth-omni status` shows `gateway: DOWN`. Cause: the gateway process isn't answering `/api/health`. Action: `paarth-omni up` (idempotent — re-provisions and restarts the supervisor if needed). If it stays down, run `paarth-omni doctor` and read the specific failing check rather than blindly retrying `up`.

**Alias shadowed / misrouted.** Symptom: `paarth-omni doctor`'s `ensure-ready.sh` step fails specifically on the resolver-path check. `alias_shadowed` means something else (a stray `*` pattern, a manual admin-UI edit) is intercepting the resolve ahead of our row; `alias_misrouted` means our own row has drifted to the wrong `comboId` (the exact out-of-band-edit scenario T16 tests for). Action for both: re-repoint via `paarth-omni combo cheap|dev`, or fix the conflicting row directly in OmniRoute's own admin UI/API if it's `alias_shadowed`. `doctor` re-checks every run, so a fix won't silently regress unnoticed.

**Restart-capped.** Symptom: `paarth-omni status` shows `restart_cap: REACHED (N/cap in last hour) — next_retry_at=<ts>`. Cause: the supervisor hit `config.json`'s `max_restarts_per_hour` (default 4) — a real circuit breaker against a crash-restart loop, not a bug. Action: wait until `next_retry_at`, or investigate *why* the gateway keeps crashing (check `~/.paarth/omni/supervisor.log`) instead of repeatedly forcing restarts.

## 5. Honest limitations — NOT bugs

- **`spend_today: unavailable`, always.** OmniRoute's usage API has no timezone-scoped, per-day-per-combo query (HLD-omniroute.md §2 G8). Reporting a number here would be a fabricated estimate presented as measured, which I15 forbids. Never estimate a figure to fill this field in — "unavailable" is the correct, honest answer.
- **Statusline shows `last global`, never a per-session figure, always.** Session correlation fails exactly as OmniRoute's design predicts it would (HLD-omniroute.md §2 G5): even with both `X-Session-Id` and `X-OmniRoute-Session-Id` headers sent, there is no queryable per-session usage endpoint. The statusline degrades honestly to a global summary rather than fabricating a per-session number.

If either of these ever shows a real number instead of `unavailable` / `last global`, treat *that* as the bug worth investigating — not the reverse.

## 6. Required: `BACKEND:` line in evidence blocks

Per I18: whenever omni backend is active (§1 detection), every `fable-parity` evidence block (see `skills/fable-parity/SKILL.md` G5) gets one additional line directly under `VERDICT:`:

```
BACKEND: omni | tier=B | model=<alias -> resolved route> | confidence=<verified|assumed> | brake=<clear|tripped: <reason>>
```

- **tier** — always `B` while on omni (§2; the master skill's model-tier table maps `backend=omni` to tier B unconditionally, regardless of which concrete model actually answered).
- **model** — the alias plus its current live resolution, e.g. `paarth-active -> dev`, read from `paarth-omni status`'s `selection:` line — never assumed or guessed.
- **confidence** — `verified` only if `paarth-omni doctor` was actually run this session and its resolver-path check passed; `assumed` otherwise. Never claim `verified` without having run `doctor`.
- **brake** — `clear` if neither `~/.paarth/auto-downgrade.flag` (the existing paarth-wide budget brake, HLD-omniroute.md §1) nor `paarth-omni status`'s `restart_cap: REACHED` is currently set; otherwise `tripped: <which one + why>`.

Example:

```
VERDICT: ship
FIXED: <what + why>
BACKEND: omni | tier=B | model=paarth-active -> dev | confidence=verified | brake=clear
VERIFIED: <commands + pass/fail counts>
NOT VERIFIED: <what wasn't checked>
FOUND ALONG THE WAY: <unrelated issues>
```

## References

None yet — `bin/paarth-omni` and `adapters/omniroute/` are the source of truth for every field cited above. If this skill and the CLI's actual output ever disagree, the CLI is ground truth; update this file, not your assumptions.
