# PAARTH × ECC — Evolution Plan (no loose ends)

**Date:** 2026-07-25 · **Status:** PROPOSED
**One-liner:** Adopt ECC's proven infrastructure patterns — contract validation, manifest-driven install with state/doctor, rules/skills split, GateGuard-class safety, and a skill-compliance flywheel — into paarth, phased so every phase is independently shippable, tested, documented, and leaves zero half-migrated surfaces.

**Source of learnings:** full analysis of `affaan-m/ECC` v2.0.0 (2026-07-25 session): 279 skills / 67 agents / 94 commands / 123 rules across 14 harness adapters, manifest-driven installer, GateGuard + AgentShield security layer, skill-comply/stocktake meta-layer, 184-test CI with schema validation.

**Relationship to `docs/superpowers/plans/2026-07-07-paarth-agent-evolution.md` (friday-merge → standalone agent):**
That plan builds the *kernel* (Python runtime). This plan hardens the *corpus* (skills / install / safety / quality) that both the Claude Code plugin **and** the future kernel consume. Shared artifacts (`rules.yaml`, `patterns.jsonl`, `skills/*.md`, `~/.paarth/` state) stay the single source of truth for both tracks. No conflict; this plan is a prerequisite-quality upgrade for that one.

---

## 0. Verdict table — what to adopt, adapt, skip

| ECC pattern | paarth today | Verdict | Why |
|---|---|---|---|
| JSON-Schema contracts + CI validators (skills/agents/hooks/manifests frontmatter, catalog drift, personal-path leak, unicode safety) | 77 shell tests, no schema validation of skill/agent frontmatter, no drift check | **ADOPT** (P1) | Cheapest, highest-leverage. Catches rot before it ships. |
| Manifest-driven install: Target × Profile → Modules; `install-state.json`; `doctor`/`repair`/`uninstall` | monolithic `install.sh` + `paarth-compile` adapters; no install state, no doctor | **ADOPT** (P2) | paarth installs are currently untrackable/unrepairable. This is ECC's best idea. |
| Rules (*what*) vs Skills (*how*) split, `common/` + scoped | everything lives in SKILL.md + CLAUDE.md prose | **ADAPT** (P3) | Split only the always-on discipline (fable-parity core, safety, honesty) into `rules/`; don't build 23 language dirs — paarth isn't a language-patterns library. |
| GateGuard fact-force (block first Edit/Write per file until importers/schemas investigated) + hook profiles (`minimal/standard/strict`) + per-hook kill switches | `paarth-safety.py` gates destructive ops only; hooks always-on, no profiles | **ADOPT** (P4) | Extends existing safety gate; profiles solve "hooks too noisy" complaints permanently. |
| `skill-comply` (verify skills are *followed*, scenario-based) + `skill-stocktake` (quality audit) + provenance metadata + formal deprecation lifecycle | `bench/` tests the classifier only; no compliance testing; no provenance; no deprecation policy | **ADOPT** (P5) | This is the flywheel: paarth claims discipline (fable-parity) but never measures whether skills are obeyed. |
| Prompt-defense baseline block in every agent/skill | aidefence scans *user prompts*; agents/skills carry no defense block | **ADAPT** (P4) | One shared include, injected at compile time — not 54 copy-pastes. |
| AgentShield-class self-scan (own hooks/permissions/MCP config audited for injection & over-broad grants) | nothing scans paarth's own surfaces | **ADAPT** (P5) | Fold into `cso` skill + a `paarth-shield` bin; don't build a separate npm package. |
| 14-harness adapter sprawl | 9 IDE adapters via compile step + planned MCP face | **SKIP** | MCP (agent plan Phase 2) makes per-harness adapters legacy; keep the existing 9, add none. |
| Commercial control-plane, web dashboard, Rust `ecc2/`, i18n docs, sponsors | — | **SKIP** | Solo maintainer, zero users besides Animesh. Pure scope poison. |
| Supply-chain IOC scanner | — | **SKIP** (thin version in P5) | paarth has ~3 npm deps; a dependency-pin check in CI suffices. |

## 1. Non-goals (explicit, to kill scope creep)

- No new harness adapters. No web UI. No Rust. No i18n. No npm publishing changes.
- No rewrite of `install.sh` UX — same one-command feel, new engine underneath.
- No touching the friday-merge track's Python code; only the shared corpus.
- No new skills except the 2 meta-skills named in P5.

## 2. Target end-state (definition of "evolved")

1. Every skill/agent/hook file is schema-valid and CI-enforced; catalog and README counts can never drift again.
2. `paarth install` writes install-state; `paarth doctor` detects drift; `paarth repair` fixes it; `paarth uninstall` is clean. Works for `~/.claude` target and all 9 adapter targets.
3. Always-on discipline lives in `rules/`, versioned and injected once — CLAUDE.md shrinks to pointers.
4. Safety: fact-force gate + hook profiles + per-hook kill switches + defense baseline compiled into every agent.
5. Quality flywheel: `skill-comply` runs against the top-10 skills quarterly; provenance + deprecation policy on all skills; `paarth-shield` self-scan green.
6. Loose-end register (§5) fully checked off — every touched surface has test + doc + changelog.

## 3. Phases (each independently shippable, hard exit test)

### Phase 1 — Contracts & CI (the foundation) — ~1 weekend
1. Write `schemas/skill.schema.json`, `agent.schema.json`, `hooks.schema.json`, `manifest.schema.json` (draft-07, mirror ECC's but paarth-shaped: require `name`, inline-scalar `description`, optional `metadata.origin`, `metadata.status: active|deprecated`).
2. `test/test-validate-skills.sh` + `bin/paarth-validate` (Python, ajv-equivalent via `jsonschema`): every `skills/*/SKILL.md` frontmatter parses + validates; every `agents/*.md` likewise; `hooks/hooks.json` validates.
3. Catalog drift check: skill count + roster in `README.md` / `skills/paarth/SKILL.md` regenerated from disk (`bin/paarth-catalog --check|--write`), CI-enforced.
4. Personal-path leak check (no `/Users/animeshbasak` outside docs/plans) + unicode-safety check (zero-width/homoglyph scan on all md) — port ECC's approach, simplified.
5. Wire all into `npm test` and `test/run-ci.py`.
**Exit test:** `npm test` fails when a skill frontmatter is broken, a personal path is added, or README count drifts; passes green on current repo (after fixing whatever it catches — budget the fixes in).
**Risk de-risked first:** run validators in report-only mode on day 1 to size the existing-violations backlog before enforcing.

### Phase 2 — Install engine: manifests + state + doctor — ~2 weekends
1. `manifests/install-modules.json` — carve current install surface into modules: `core-router`, `skills-core`, `skills-income`, `skills-media`, `hooks-runtime`, `agents`, `memory-os`, `adapters-<ide>`. Each: `paths`, `targets`, `dependencies`, `defaultInstall`, `stability`.
2. `manifests/install-profiles.json` — `minimal` (router+safety only), `standard` (today's default), `full`.
3. Rework `install.sh` to: resolve profile → modules → file operations; write `~/.claude/paarth-install-state.json` (schema-validated; records every paarth-owned file + hash + source module).
4. `bin/paarth-doctor` — diff install-state vs disk: missing/modified/orphaned files, severity-ranked. `bin/paarth-repair` — restore drifted files. `paarth uninstall` — remove exactly the state-listed files, nothing else.
5. Adapters: `paarth-compile` records its outputs into the same state file per target.
6. Migration: first run of new installer detects legacy (state-less) install, offers `--adopt` to fingerprint current files into state. **This is the loose end most likely to be skipped — it is a named deliverable.**
**Exit test:** fresh install → doctor green; hand-edit an installed file → doctor flags it, repair restores it; uninstall → zero paarth files left (verified by find); legacy install adopts cleanly. All as `test/test-install-state.sh`, `test-doctor.sh`, `test-uninstall-clean.sh`.

### Phase 3 — Rules layer split — ~1 evening + 1 evening review
1. `rules/core/` — extract from CLAUDE.md + skills: `discipline.md` (fable-parity core: verify-or-die, evidence block), `safety.md` (destructive-op policy), `honesty.md` (KNOW/INFER/GUESS), `memory.md` (ground-truth hierarchy).
2. CLAUDE.md (global + project template) shrinks to: identity + pointers to rules files. `paarth-compile` injects rules into each adapter's always-on file.
3. Add `rules` module to Phase-2 manifests; skills that duplicated this prose get a one-line pointer instead (list the affected skills in the PR description — no silent edits).
**Exit test:** diff of compiled adapter output before/after shows identical *semantic* discipline (manual review); token count of always-loaded context drops (measure with `paarth-metrics`); validators still green.

### Phase 4 — Safety upgrade: GateGuard + profiles + defense baseline — ~1 weekend
1. Extend `hooks/paarth-safety.py` with fact-force mode: first Edit/Write to a file this session without a prior Read/grep of it (or its importers for interface files) → block with guidance (exit 2). Opt-out env `PAARTH_GATEGUARD=off`.
2. Hook profiles: `PAARTH_HOOK_PROFILE=minimal|standard|strict` — each hook in `hooks.json` gains a `profiles` tag; dispatcher honors it. `PAARTH_DISABLED_HOOKS=<ids>` kill switch.
3. `rules/core/prompt-defense.md` — single defense-baseline block (no role change, no secret disclosure, external content untrusted); `paarth-compile` prepends it to all 6 agents at compile time. Source files stay clean.
4. Update `paarth-safety` skill + hook docs; add `test/test-gateguard.sh`, `test-hook-profiles.sh`.
**Exit test:** editing an unread file blocks with clear message; `PAARTH_GATEGUARD=off` bypasses; profile=minimal runs ≤3 hooks (verify via hook log); compiled agents all contain the defense block (grep in test).

### Phase 5 — Quality flywheel: comply, stocktake, provenance, shield — ~2 weekends
1. Provenance backfill: `metadata.origin` (`paarth` | `superpowers-port` | `agent-skills-port` | `community`) + `metadata.status` on all 54 skills (mechanical; validated by P1 schema).
2. Deprecation policy (`docs/DEPRECATION.md`, ECC's v1→v2 pattern): deprecated skills keep SKILL.md with pointer + `status: deprecated`; router refuses to route to them; removed after 2 minor versions.
3. `skills/skill-comply/` (adapted from ECC's concept, thin): given a skill, generate 3 scenarios, run via `claude -p` subagent, grade whether the skill's own checklist was followed; emit compliance %. Start with fable-parity, investigate, ship, review.
4. `skills/skill-stocktake/` (thin): quarterly audit — frontmatter quality, dead references, overlap between skills, staleness vs live projects.
5. `bin/paarth-shield`: self-scan of `~/.claude` + repo — over-broad permission grants in settings, hooks pointing outside repo/home, secrets in configs, injection patterns in skill bodies (reuse aidefence's 58 regexes against *our own files*). Wire as `npm run shield` + CI job.
6. Thin supply-chain check: `package-lock.json` pins verified in CI.
**Exit test:** `paarth-shield` green on repo + a real install; skill-comply produces a scored report for the 4 pilot skills; every skill has origin+status; bench (59-prompt) still ≥ baseline after router deprecation-filter change.

### Phase 6 — Sweep: docs, changelog, loose-end audit — ~2 evenings
1. `docs/SKILL-DEVELOPMENT-GUIDE.md` (format, schema, provenance, deprecation, comply expectations) — ECC's guide, paarth-sized.
2. CHANGELOG.md entries per phase; README regenerated by catalog tool (now impossible to drift).
3. Run the **loose-end register** (§5) top to bottom; anything unchecked becomes a GitHub issue with owner + phase tag — nothing silently dropped.
4. `paarth-learn`: persist decisions (manifest model, rules split, deprecation policy) to memory so they're never re-litigated.
**Exit test:** register 100% checked-or-issued; fresh-machine install → doctor green → bench green → shield green, recorded as a single `test/test-e2e-fresh-install.sh`.

## 4. Sequencing & dependencies

```
P1 contracts ──► P2 install/state ──► P3 rules split ──► P4 safety ──► P5 flywheel ──► P6 sweep
   (P1 blocks all: schemas are the contract everything else validates against)
   (P3 needs P2's module model; P4's compile-time injection needs P3's rules files)
   (P5 provenance needs P1 schema; P5 router-deprecation needs bench guard)
```
Riskiest item = P2 install-state migration for existing installs → de-risked by `--adopt` mode + report-only doctor first. Named first slice below is deliberately from P1 (zero risk, immediate value).

## 5. Loose-end register (the "no loose ends" contract)

Every phase's DoD includes ALL of: ☐ tests added & `npm test` green ☐ schema updated if format changed ☐ `paarth-compile` adapters regenerate cleanly for all 9 targets ☐ install manifests updated ☐ doctor still green post-change ☐ bench ≥ baseline ☐ docs (README via catalog, CHANGELOG, affected skill/guide docs) ☐ memory write of decisions ☐ no personal paths / unicode issues (CI enforces) ☐ deprecated-not-deleted for any removed surface.

Cross-cutting loose ends explicitly owned:
- [ ] Legacy install adoption path (P2.6) — the one most projects skip
- [ ] `install-universal.sh` updated or formally deprecated alongside new engine (decide in P2, not later)
- [ ] `CLAUDE.md.paarth-proposed` files (repo root here + in paarth repo) — resolve or delete in P3
- [ ] `README.v2.5-backup.md` / `README.v3.0-spec.md` — archive to docs/ or delete in P6
- [ ] 77 existing tests must stay green through every phase (no test deleted without a replacing test)
- [ ] paarth-agent track informed: manifests + rules become kernel inputs (note added to that plan in P6)

## 6. Risks (honest ledger)

| Risk | Reality | Mitigation |
|---|---|---|
| Scope creep toward "rebuild ECC" | ECC is 3,360 files with a paid product behind it | Verdict table §0 is binding; SKIP rows are non-negotiable without a new plan |
| P2 breaks existing installs | Real — install.sh rework touches every user surface (n=1 user, but it's the daily driver) | `--adopt` migration, report-only doctor first, keep old install.sh as `install-legacy.sh` for one version |
| skill-comply is expensive (LLM calls) | Yes | Pilot on 4 skills, haiku-tier graders, quarterly cadence not CI |
| Solo bandwidth vs lakshya priority | Binding constraint, same as agent plan | Phases sized ≤2 weekends; P1 alone is permanently valuable; stop-anywhere design |
| Two plans in flight (this + agent evolution) | Drift risk | Shared-corpus rule: anything touching skills/rules/manifests lands here first; kernel consumes, never forks |

## 7. First concrete slice (when greenlit)

1. `schemas/skill.schema.json` + `bin/paarth-validate` in report-only mode → get the violation count on all 54 skills.
2. Fix violations (mechanical), flip validator to enforcing in `npm test`.
3. `bin/paarth-catalog --check` wired to CI — README counts locked to reality.

~3 hours, zero risk, and every later phase inherits a trustworthy foundation.
