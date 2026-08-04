# Changelog

All notable changes to PAARTH (formerly SuperAgent, renamed in v4.0.0) are documented here.

---

## v4.1.0 — 2026-08-04 (Honest numbers, tighter state)

A release about not lying to you. Unknown costs now say so instead of rendering as `$0.00`, state files are locked down to their intended permissions, and the one architecture PAARTH explored and rejected is documented rather than quietly dropped.

### Changed

- OmniRoute continuity spike archived to `spike/omniroute-1a` (tag `spike/omniroute-1a-snapshot`); lessons in [docs/OMNIROUTE-LESSONS.md](docs/OMNIROUTE-LESSONS.md). Phase 1A was never merged to `main` — PAARTH routes tasks and does not operate a gateway process. Recon documents kept in `architecture/archive/`.
- `paarth-cost` now labels every figure it prints as **measured**, **estimated**, or **unavailable**. An unknown value is never rendered as `$0.00`. Carried over from the spike's honesty discipline; no gateway dependency.

### Security

- `paarth-doctor` audits `~/.paarth` permissions (files `0600`, dirs `0700`) and reports drift; `paarth-doctor --fix-perms` repairs it.

---

## v4.0.0 — 2026-07-04 (PAARTH — the rebrand)

SuperAgent is now **PAARTH — Proactive Agentic AI for Routing, Telemetry & Heuristics**. Full clean rename, no aliases.

### Renamed

| Surface | Old | New |
|---|---|---|
| CLI tools (27) | `superagent-*` | `paarth-*` |
| Env vars | `SUPERAGENT_*` | `PAARTH_*` |
| State dir | `~/.superagent` | `~/.paarth` (auto-migrated once by the state-init hook) |
| Memory MCP | `superagent-memory-mcp` / `superagent-memory` | `paarth-memory-mcp` / `paarth-memory` |
| Router skill / slash | `superagent`, `/superagent` | `paarth`, `/paarth` |
| Brain agent | `superagent-brain` | `paarth-brain` |
| GitHub repo | animeshbasak/SuperAgent | animeshbasak/Paarth (old URLs redirect) |

### Changed

- New animated hero (`docs/media/hero-paarth.svg`) — PAARTH wordmark, acronym, arrow-through-nodes routing motif.
- README rebuilt for visibility: capability map with verified counts up front, TOC, quickstart, reorganized sections.
- Historical CHANGELOG entries, dated plan docs, and upstream attribution URLs intentionally keep the old name — history is not rewritten.

### Migration

Nothing manual: reinstall (`./install.sh`) refreshes symlinks and hook paths; the state-init hook moves `~/.superagent` → `~/.paarth` on first run. Scripts calling `superagent-*` binaries or `SUPERAGENT_*` env vars must switch to the new names — no compatibility aliases ship (clean break by design).

---

## v3.6.0 — 2026-07-04 (Income pack — 20 `income:*` skills)

SuperAgent learns to make money, not just software: marketing, sales, startup, creator, and dev-consulting skills, fully routed.

### Added

- **20 `income:*` skills** in repo `skills/` (auto-symlinked, compiled to all platforms). 17 vendored from the community skill ecosystem — every file license-gated (MIT/Apache-2.0 only), fetched at a **pinned commit SHA**, adapted (namespaced frontmatter, dead cross-links removed, MCP references made conditional), and screened with `superagent-aidefence scan` + dangerous-pattern greps. 3 first-party originals for dev income: `freelance-proposals`, `productized-service`, `mvp-scope`. Full provenance: `docs/ATTRIBUTION.md`. Sources: coreyhaines31/marketingskills (36k★, 10 skills), anthropics/knowledge-work-plugins (official, sales-outreach), whawkinsiv/solo-founder-superpowers (validate-idea, growth), mohitagw15856/pm-claude-skills (investor-pitch, gtm-strategy), plus YouTube/LinkedIn one-offs. Excluded after screening: a LinkedIn cookie-scraper and all sub-1★ mirrors.
- **15 routing rules** (`outreach`, `copywriting`, `seo`, `cro`, `pricing-strategy`, `social-content`, `product-launch`, `email-marketing`, `paid-ads`, `startup-validate`, `pitch-gtm`, `growth`, `creator-platform`, `freelance`, `mvp-scope`) — 48 → 63 rules; **14 new bench prompts** — 45 → 59, hard gate green.
- `test/test-income-skills.sh` — pack integrity: frontmatter convention, per-file aidefence screen, dangerous-instruction grep, count floor.

### Fixed

- Routing precision: `ui` no longer fires on marketing prompts ("landing page copy", "design pricing tiers"), `security` no longer fires on non-security audits ("audit the signup flow"), `email-marketing` yields "cold email sequence" to outreach. Two bench goldens (#37, #43) that had baked in the old ui over-fire were corrected to the cleaner chains.
- README: stale "8 step-by-step engineering skills" agent-skills credit corrected to 16.

---

## v3.5.0 — 2026-07-03 (CI matrix — public receipts)

Roadmap #2 shipped (was #1 after auto-capture landed): the gates that ran locally now run publicly on every PR.

### Added

- **GitHub Actions CI matrix** (`.github/workflows/ci.yml`): three jobs on push/PR to main — the shell suite on ubuntu + macos, the memory-os pytest suite (196 tests) on ubuntu + macos via `pip install -e "bin/superagent-memory-mcp[dev]"`, and the 45-prompt routing bench with its hard gate (avg ≥ 0.90, fails ≤ 2).
- **`test/run-ci.py`** — portable CI shell-test runner with per-test timeouts and an explicit, reasoned skip list (only the 5 install.sh tests, which hang on `mempalace mine` on a fresh box). Every skip is printed in the CI log — no silent truncation. `test-canary.sh` runs in CI: audit showed it self-hosts its own mock on :18082 and only fails on dev machines where the real proxy holds the port.

---

## v3.4.0 — 2026-07-03 (Session auto-capture)

Roadmap #1 shipped: memory grows without anyone calling `memory_write`.

### Added

- **`superagent-capture` — session auto-capture into memory-os.** The distill Stop hook now pipes its payload to a new stdlib-only Python bin that parses the session transcript (last 800 lines, `SUPERAGENT_CAPTURE_TAIL_LINES`) and writes rule-based distillations through `memory_os.tools.memory_write` — inheriting sanitization, audit, FTS indexing, decay, and batch dedup. Per session: one `kind="session"` summary (first prompt, message/tool counts, files edited, outcome), up to 3 `decision` entries (decision-phrase regex), up to 3 `feedback` entries (correction regex). Stop fires every turn, so writes are **upserts**: prior entries tagged `session:<id>` are forgotten and replaced — one live summary per session, always current. No API calls, sub-second, always exits 0. Kill switch `SUPERAGENT_AUTO_CAPTURE=0|false|off`. Namespace = memory-os git-root hash (`namespace_for(cwd)`), kept distinct from the learnings project-hash.
- First **real-schema transcript fixture** (`test/fixtures/transcript-real.jsonl`: nested `.message.role`, block-array content, `tool_use` entries) + `test/test-capture.sh` (extraction, upsert, cross-session, kill switch, missing-transcript).

### Fixed

- **Distill correction extraction never worked on real transcripts.** The jq filter read top-level `.role`/`.content`, but real Claude Code transcripts nest them under `.message.*` with block-array content — corrections were only ever extracted from the simplified test fixture. The filter now handles both schemas; `test-distill.sh` covers both (and isolates `$HOME` so hook tests no longer write to the real learnings/memory stores).

---

## v3.3.0 — 2026-07-02 (The brain learns + injection budget)

Two token-savings features: the learning loop now actually learns from real usage, and every hook injection respects a hard token budget.

### Fixed

- **Learning loop promoted zero patterns from real data.** `superagent-patterns promote` grouped routes by a fingerprint of the full task wording + chain, so differently-worded tasks never accumulated the required 3 repeats — `patterns.jsonl` stayed empty forever (verified: 25 real routes → 25 groups of 1). Promote now groups by **chain alone**; the stored `signal` is the top-8 most frequent meaningful words across the group's tasks, so the classifier's token-overlap matching still works. Pattern ids now hash the chain only (stable as the signal drifts).
- **Gate dead zone.** Promote seeds `useCount=3` but the classifier gated patterns at `useCount>=5`, muting every fresh pattern. `GATE_USE` default is now 3 (env override `SUPERAGENT_LEARNING_CLASSIFIER_GATE_USE_COUNT` unchanged).
- **Subagent-stop noise.** `hooks/superagent-subagent-stop.py` no longer logs routes for empty-description subagent stops.

### Added

- **Failure-aware success rates.** Promote now blends `done` vs `halt`/`fail` outcomes per chain with a Laplace-style prior: `successRate = (done + 0.6·2)/(total + 2)` (prior weight via `SUPERAGENT_LEARNING_PRIOR_WEIGHT`). Chains that halt often score lower and fall below the classifier's 0.6 gate — the brain learns from mistakes, not just wins.
- **Adaptive injection budget.** Both `superagent-prompt-submit.py` and `superagent-session-start.py` now estimate injected tokens (chars/4) and enforce `SUPERAGENT_INJECT_BUDGET_TOKENS` (default 600). The per-prompt optimized-prompt block is dropped whole when it doesn't fit (never truncated); the SessionStart routes list shrinks 5→3→1→0 to fit. Every drop is logged to `~/.superagent/metrics/inject.jsonl` (`est_saved_tokens`) so savings are measurable. Kill switch: `SUPERAGENT_INJECT_BUDGET=0`. SessionStart also gets a dedicated kill switch `SUPERAGENT_SESSION_CONTEXT=0`.
- **Configurable wake-up size.** The mempalace wake-up call in the `/superagent` router is now `head -n "${SUPERAGENT_WAKE_LINES:-40}"` (was a fixed 60 lines) — ~30% less session-start context by default.
- Tests: rewritten `test-patterns-promote.sh` (differently-worded grouping + halt blending), extended `test-classify-patterns.sh` (fresh useCount=3 pattern usable) and `test-hook-prompt-submit.sh` (budget drop/kill-switch/generous), new `test-hook-session-start.sh`. Routing bench: 45/45, avg 1.000.

---

## v3.2.0 — 2026-06-17 (Context efficiency — fewer tokens in and out)

Cut tokens in *and* out of the model, make the knowledge graph persistent, and add organisation-level governance. Memory-OS bumped to v0.3.0; 196 pytest + 73 shell tests green.

### Added

- **`superagent-org-policy` — organisation-wide restriction policy.** One persistent file (`~/.superagent/org-policy.json`) encodes three restrictions an org imposes on every SuperAgent session on a machine: a spend cap (`monthly_budget_usd`), a model-usage allowlist (`allowed_model_tiers` — e.g. local/haiku only), and per-project redaction for shared reports (`redact_projects`). New CLI `bin/superagent-org-policy` with `show` / `set` / `check`; `check --model NAME` is the reusable gate (exit 3 when off-policy). Enforced in two places: `superagent-report --org-policy` adds a compliance section (spend vs cap, off-policy calls, redacted per-project spend), and the `superagent-safety` PreToolUse hook now asks for confirmation before any Bash command that selects an off-policy model tier (`--model`, `*_MODEL=`, `superagent-switch to`). Kill switch `SUPERAGENT_ORG_POLICY=off`. 24 smoke tests (`test/test-org-policy.sh`, `test/test-hook-safety.sh`) + 10 added to `test/test-report.sh`.
- **`superagent-report` — org-pilot before/after report.** Aggregates the telemetry SuperAgent already writes locally (cost ledger, route outcomes, prompt-optimization log, memory savings) into a one-page markdown report (or `--json`) for budget owners: spend by model tier with an Opus-rate ceiling comparison, measured savings, routing reliability with verification-gate counts. Only measured numbers — empty sources render "no data", never an extrapolated figure. `--days N`, `--project PATH`, `--out FILE`, `--org-policy [FILE]`. 26 smoke tests (`test/test-report.sh`). Plan: `docs/plans/2026-06-12-superagent-report.md`.

- **`superagent-optimize` — brain step 0 prompt optimization.** Every prompt is rewritten into a tight directive before Claude acts on it: politeness/filler stripped, polite questions converted to imperatives, rambling multi-ask prompts split into numbered steps. Deterministic and rule-based (no API call), so it runs inside the `UserPromptSubmit` hook (<2s) and injects an "Optimized prompt" block as the operative task. Wired into the `/superagent` router (new step 3) and the `superagent-brain` agent (Step 0). Slash commands, markup/XML payloads, and very short prompts pass through untouched. Kill switch: `SUPERAGENT_OPTIMIZE=0`. Runs logged to `~/.superagent/brain/optimizations.jsonl`. 14 smoke tests (`test/test-optimize.sh`) + 3 new hook assertions.

- **Memory-OS v0.3.0 — context-efficiency layer (Headroom-inspired).** Four additions that cut tokens in and out of the model, all local-first and reversible:
  - **CCR (Compress-Cache-Retrieve)** — a `ccr_cache` table + `CCRStore` make aggressive compression *reversible*: bulky content is dropped from context but cached by `sha256[:12]`, and the LLM pulls the original back on demand via a new MCP tool `memory_retrieve(token, query?)`. Dropped content is represented by the sentinel token `ccr:<hash>:<count>`; TTL-expiry + `prune_expired` keep the cache bounded. 19 tests (`test/test_ccr.py`).
  - **SmartCrusher + content router** — statistical compression of JSON arrays-of-objects: rows are scored by field-rarity and numeric-outlier z-score, the top fraction (plus first+last) is kept, and the remainder collapses to one CCR sentinel so the result stays valid JSON. A content router classifies json/code/log/diff/text and applies the crusher to JSON (other types stubbed pass-through). Pure stdlib, `memory_os/compress/`. 23 tests (`test/test_compress.py`).
  - **Persistent knowledge graph** — the one-shot `graphify` graph becomes a queryable memory tier. New `entities` + `triples` tables (temporal provenance via `valid_from`/`valid_to`), `jobs/graph_ingest.py` ingests `graphify-out/graph.json` (idempotent, confidence-typed EXTRACTED/INFERRED/AMBIGUOUS), entity dedup reuses the cosine≥0.92 logic, and three MCP tools — `graph_ingest`, `graph_query` (fuses entity matches + incident relations, RRF-blended with text recall when available), `graph_neighbors`. 20 tests (`test/test_graph.py`).
  - **`superagent-verbosity` — output-token shaper.** New CLI recommends a terseness level 0–5 from behavioral signals in `routes.jsonl` (`level = clamp(round(5·(1−halt_rate)),0,5)`, neutral 3 when history is sparse) and emits a system-prompt note. Stdlib-only. 16 smoke tests (`test/test-verbosity.sh`).

### Fixed

- **`install.sh` now re-syncs `superagent-brain.md` on every run** — the Step 5 agent copy was gated behind only-if-missing, so dev reinstalls never picked up brain changes. Reinstall (`bash install.sh`) now autowires everything: bins, hooks, agents, skills.

---

## v3.1.0 — 2026-06-11 (Memory-OS — one memory, every tool)

Cross-platform persistent memory served over MCP. What you teach Claude Code on Monday, Cursor knows on Tuesday. Phases 0–6 of the [Memory-OS plan](docs/plans/2026-06-03-memory-os-integration.md), complete.

### Added

- **`superagent-memory-mcp` v0.2.0** — Python MCP server: 5 tools (`memory_recall` / `memory_write` / `memory_list` / `memory_pin` / `memory_forget`), SQLite + FTS5, namespaced per git-root. Zero-dep default install.
- **Hybrid vector recall (opt-in)** — `SUPERAGENT_MEMORY_VECTOR=on` blends BM25 with embedding cosine via reciprocal rank fusion. Local-first embeddings (Ollama `nomic-embed-text` → OpenRouter explicit fallback); Qdrant sidecar via `docker/docker-compose.yml`, in-memory store fallback. Failed embeds never fail writes; recall degrades to FTS when the vector backend is down.
- **Lifecycle automation** — weekly decay (`90d old + 30d idle`, pinned exempt, launchd/crontab installer), semantic dedup (`cosine ≥0.92`, namespace-scoped, access-count folding), all soft-delete + audited.
- **`superagent-memory stats`** — local-only usage counters (recall/write/dedup/decay) + store aggregates. `SUPERAGENT_MEMORY_TELEMETRY=off` to disable. Nothing leaves the SQLite file.
- **`superagent-memory bench`** — rediscovery harness, keyword vs paraphrase probes, FTS-only vs hybrid. **Measured: paraphrase rediscovery 0% → 100% (+100 pts; ship gate was ≥30), keyword split unregressed.** `--real` benches against live Ollama.
- **Per-platform adapters** — Claude Code, Cursor, Gemini CLI (stable); Copilot, Antigravity (experimental). Ground Truth Hierarchy block injected so recalled memory outranks training data.
- **Docs** — `docs/memory-os-quickstart.md` (per-platform setup + env reference), `docs/agent-memory.md` Memory-OS section (3-tier memory model + bench results).

### Security

- **Pin path traversal fixed** — namespaces locked to `[A-Za-z0-9_.-]{1,64}` (no `..`) at the storage entry point; pin writes verify containment in the pin dir.
- **Mass-forget guard** — LIKE-pattern forgets require ≥3 literal characters; `memory_forget("%")` can no longer soft-wipe a namespace.
- **Write sanitization** — 12 prompt-injection pattern classes redacted on write; high-density payloads rejected. Residual risks documented in the MCP README "Security model".
- 23 security regression tests.

### Tests

- Memory-OS suite: **134 pytest tests** (schema, migration, decay, dedup, vector recall, RRF, embedder chain, telemetry, bench, security).

## v3.0.0 — 2026-05-14 (References Integration Pack — v3 capstone)

The v3 capstone release. Closes the trilogy (v2.4 Wave 1 / v2.5 Wave 2 / v2.6 Wave 3) by absorbing best-of from three upstream projects in `references/`.

### Added

- **`scraping` skill + `bin/superagent-scrape`** — distilled from [Scrapling](https://github.com/D4Vinci/Scrapling) (D4Vinci). Adopts the upstream AgentSkill-spec SKILL.md; wraps the Python library via a thin bash CLI (install / fetch / browser / status). Per-user venv at `~/.superagent/scraping/.venv` (lazy install). `--ai-targeted` prompt-injection protection preserved.
- **`agent-pool` skill + `bin/superagent-pool`** — distilled from [Octogent](https://github.com/hesamsheikh/octogent) (Hesam Sheikh). Multi-Claude-Code parallel-session orchestration. Cooperative model: `spawn` emits a directive (no daemon, no process forking); the calling skill invokes the Agent tool. State lives at `~/.superagent/pool/{tags,abandons}.jsonl`. Distinguishes from Wave 2 specialist agents in its SKILL.md hand-off table.
- **`dynamic-skills` skill + `bin/superagent-reload`** — distilled from [jcode](https://github.com/1jehuang/jcode) (1jehuang) PLAN_MCP_SKILLS.md Phase 1. Bash equivalent of "rescan + reload" — `list / sync / diff / status` subcommands. Honestly documents the limit: Claude Code doesn't expose a runtime skill-reload API to hooks, so the bin updates files; user/agent triggers the rescan via `/reload` or session restart.

### Changed

- `skills/superagent/brain/rules.yaml` gains 3 new rules: `scraping`, `agent-pool`, `dynamic-skills`.
- All 7 adapters recompiled (32 skills + core = 33 rules; Continue, Windsurf, Gemini regenerated cleanly).

### Migration

- No state migration required. New state subdirs (`~/.superagent/scraping/`, `~/.superagent/pool/`) are auto-created by their respective bins on first use.
- Existing v2.6 installs picking up v3.0.0 should re-run `bash install.sh` to install the 3 new bins to `~/.local/bin/`.

### Bench

- 45 prompts (3 added for the new skills: scraping, agent-pool, dynamic-skills). Hard gate ≥85% maintained; current AVG 1.000.

### Stats

- 32 skills (was 29 in v2.6)
- 22 bins (was 19 in v2.6)
- 6 specialist dispatch agents
- 9 Claude Code hooks
- 45/45 bench prompts pass
- 58+ smoke tests pass

### Credits

- [Scrapling](https://github.com/D4Vinci/Scrapling) by D4Vinci — original web-scraping framework + AgentSkill.
- [Octogent](https://github.com/hesamsheikh/octogent) by Hesam Sheikh — original multi-Claude-Code orchestrator.
- [jcode](https://github.com/1jehuang/jcode) by 1jehuang — original PLAN_MCP_SKILLS hot-reload design.

---

## v2.6.0 — 2026-05-13 (Wave 3: Methodology & Quality)

### Added
- **SPARC pipeline** (§8.1) — 5-phase gate-enforced methodology orchestrator. `bin/superagent-sparc` with `init <slug>` / `gate` / `advance` / `report` / `status` subcommands. Per-feature state under `~/.superagent/sparc/<slug>/` with `spec.md` → `pseudo.md` → `arch.md` → `refine.md` → `complete.md` artifacts. **Boolean gates per phase — no 0.0-1.0 quality scores.** Refuses to advance until the current gate passes.
- **Testgen** (§8.2) — `bin/superagent-testgen` with `scan` / `gap` / `suggest` / `status` subcommands. Coverage adapter for jest + pytest. Gap detection sorts by `gap × LOC`. `suggest <file>` emits a markdown skeleton with uncovered ranges + named symbols. **Testgen never writes test bodies.**
- **Diff-risk** (§8.3) — `bin/superagent-diff-risk` with `classify` / `impact` / `reviewers` / `report` subcommands. 7-type classifier, IMPACT_KEYWORDS score → `low/medium/high/critical`, 5 risk-factor booleans, CODEOWNERS reviewer recommendation. No GitHub API.
- **3 new user-facing skills**: `sparc`, `testgen`, `diff-risk`.
- **3 new slash commands**: `/sparc`, `/testgen`, `/diff-risk` (with legacy `/jujutsu` alias).

### Changed
- `skills/review/SKILL.md` — gains "Step 0 — diff-risk pre-check" that calls `superagent-diff-risk` and `superagent-testgen status` before the 6-point checklist.
- `skills/ship/SKILL.md` — gains "12b. Diff-risk pre-push gate". `high`/`critical` impact triggers force-confirm. Testgen `BELOW THRESHOLD` warns (warn-only by default).
- `skills/superagent/brain/rules.yaml` gains 3 new rules routing sparc/testgen/diff-risk keywords.

### Migration
- `install.sh` scaffolds `~/.superagent/{sparc,testgen,diff}/` and seeds `min-coverage.txt=70`. Drops `~/.superagent/.wave-3.installed` marker. Idempotent.

### Bench
- 42 prompts (5 added for Wave 3). Hard gate ≥85%; current AVG 1.000.

---

## v2.5.0 — 2026-05-12 (Wave 2: Autonomous & Safe)

### Added
- **AIDefence — per-prompt scan** (§7.1). `bin/superagent-aidefence` ships with 58 regex patterns across 6 attack categories (instruction_override, role_switching, prompt_injection, jailbreak, encoding_attack, context_manipulation) plus 8 PII detectors (email, phone, SSN, credit card, Anthropic/AWS/OpenAI/GitHub keys). Wired into `UserPromptSubmit` hook: critical severity → `deny`, high → `ask`, medium/PII → log only. Adaptive EMA effectiveness from `feedback` subcommand. Default off — opt-in via `superagent-aidefence enable`. 100-prompt corpus gate: FP<5%, TP>85%.
- **5 specialist dispatch agents** (§7.2): `architect`, `coder`, `reviewer`, `security-architect`, `tester`. Each carries a scoped `PreToolUse` safety hook so the gate survives subagent dispatch. Classifier routes specialist keywords to `agent:<name>` chain entries.
- **JSONL observability** (§7.3). 4 new bins: `superagent-obs` (canonical span + metric emitter), `superagent-trace` (parent-child tree with p95 bottleneck flag), `superagent-metrics` (counter SUM, gauge LAST, histogram p50/p95/p99 + rolling-mean anomaly), `superagent-obs-rotate` (daily rotation + 30d retention). `superagent-tracker.sh` now emits a span + `agent_token_usage` histogram on every tool call. Stop hook rotates daily via `.last-rotate-<YYYYMMDD>` marker.
- **Autopilot — `/loop` + pattern-driven prediction** (§7.4). `bin/superagent-autopilot` with bounded state (maxIterations ≤ 1000, timeoutMinutes ≤ 1440, history ≤ 50). 3-source task discovery (markdown checkboxes, `routes.jsonl outcome:halt`, `tasks.md`). `predict` uses `patterns.jsonl` from Wave 1 with a 0.7 confidence threshold. `iter` checks `auto-downgrade.flag` first (budget gate), then emits a `ScheduleWakeup` directive at 270s for cache-warm wake-ups (under Anthropic's 300s TTL). Default off.
- **3 new user-facing skills**: `aidefence`, `observability`, `autopilot`. Three slash commands: `/aidefence`, `/observe`, `/autopilot`.

### Changed
- `hooks/superagent-prompt-submit.py` now calls AIDefence when enabled flag present; degrades silently on missing bin or non-zero exit.
- `hooks/superagent-tracker.sh` emits Wave 2 obs records (span + token-usage metric) in addition to the v2 cost record.
- `hooks/superagent-distill.sh` calls `superagent-obs-rotate` on every Stop event (idempotent via daily marker).
- `skills/superagent/brain/rules.yaml` gains 9 new rules: 5 specialist routers (`agent-architect`/`agent-coder`/`agent-reviewer`/`agent-security-architect`/`agent-tester`) + `autopilot` + `observability` + `aidefence`. `agent-coder` regex covers `implement <feature>` / `refactor X` / `debug X` triggers.

### Migration
- `install.sh` scaffolds `~/.superagent/{aidefence,obs,autopilot}/` and seeds default `patterns.json` + autopilot `state.json`. Drops `~/.superagent/.wave-2.installed` marker. Idempotent — re-running install never duplicates state.

### Bench
- 37 prompts (6 added for Wave 2 keywords: threat-model, trace, p95 latency, scan prompt, autopilot, design API). Hard gate ≥85% maintained; current AVG 1.000.

---

## v2.4.0 — 2026-05-09 (Wave 1: Foundation)

### Added
- **Hooks lifecycle expanded** — 5 net-new events: `UserPromptSubmit`, `SubagentStop`, `Notification`, `PermissionRequest`, `PreCompact`. Total wired hooks: 4 → 9.
- **Learning loop** — `~/.superagent/brain/patterns.jsonl` store with promote/decay/protect/prune. Classifier prepends matched chains when `successRate ≥ 0.6 AND useCount ≥ 5`.
- **Cost-tracker schema v2** — 4-dim pricing (input/output/cache_write/cache_read), `pricing_version` field, v1 records auto-detected and treated as `output_tokens` only.
- **Budget alerts + auto-downgrade** — `bin/superagent-cost-alerts`, `~/.superagent/cost/budget.json`, `~/.superagent/auto-downgrade.flag`. Tiered alerts at 50/75/90/100% of daily budget.
- **`superagent-learn-loop` skill** — user-facing skill for the learning loop.
- **`cost-budget` skill** — user-facing skill for budget enforcement.
- **`bin/superagent-patterns`** — pattern store CLI.
- **`bin/superagent-cost-alerts`** — alert emitter + flag manager.
- **`~/.superagent/defaults.toml`** — single source of truth for magic numbers.

### Changed
- `auto-fallback` skill honors `auto-downgrade.flag` for in-Anthropic tier shifts (precedence: budget > rate-limit > preference).
- `superagent-classify` reads `patterns.jsonl` after `rules.yaml`.
- `superagent-tracker.sh` writes 4-dim records.
- `superagent-distill.sh` calls `superagent-patterns promote && decay` at session Stop.

### Migration
- v1 `calls.jsonl` records auto-detected and read transparently (no rewrite).
- Backup of pre-Wave-1 `calls.jsonl` saved to `~/.superagent/cost/calls.v1.jsonl.bak`.
- Idempotency marker at `~/.superagent/.wave-1.installed`.

### Bench
- 31 prompts (5 added for Wave 1 keywords: cost-budget, learn-loop, meta-routes, permission, tier-downgrade). Gate ≥85% routing accuracy; current avg 1.000.

---

## v2.2.0 — 2026-04-30

The multi-domain + cost-aware-routing release. SuperAgent now expands beyond code into video generation, and ships a cost-aware fallback brain that auto-routes to free/local LLMs when Anthropic limits approach. 4-engineer parallel review (skills/install/routing/marketing) drove this release; the locked plan is at `docs/plans/superagent-v2-2-multi-domain.md`.

### Added
- **`video-craft` skill** — HTML → MP4 via [hyperframes](https://github.com/heygen-com/hyperframes). 5 reference docs (architecture, animations, catalog, pipeline) + 4 production recipes (hello-world, product-ad-30s, data-driven-chart, lower-third-overlay). Triggers on "make a video", "render MP4", "lower third", "product ad", "GSAP", etc.
- **`free-llm` skill** — set up [free-claude-code](https://github.com/Alishahryar1/free-claude-code) as a transparent Anthropic-compatible proxy on port `:18082`. Privacy default: local-only (Ollama / llama.cpp); cloud free-tier (NIM, OpenRouter, DeepSeek) is opt-in only.
- **`auto-fallback` skill** — decides when to switch backends based on `meta.complexity` + budget signal. Trivial → suggest local, complex + over-budget → keep Anthropic with warning.
- **`bin/superagent-switch` CLI** — hot-swap LLM backend. Subcommands: `list` / `to <model>` / `back` / `auto on|off` / `status` / `canary <model> --depth=3`. flock + atomic writes throughout.
- **`hooks/superagent-limit-watch.sh`** — `UserPromptSubmit` hook (NOT PreToolUse). Reads `superagent-cost today --json`, fires warning when spend > 80%, 5h-limit < 30 min, or 429 burst >= 3 in 60s.
- **3-step canary preflight** — `Read → Edit → Bash` with fixtures under `test/canary-fixtures/`. Refuses switch if any step fails. Catches local-LLM tool-use breakage before it corrupts files.
- **`meta.complexity` field** in classifier output — `trivial | moderate | complex`. Namespaced under `meta` to preserve top-level JSON shape (existing 18 tests still pass). Compound matches use precedence `complex > moderate > trivial` (worst-case wins).
- **Bundles directory** — `bundles/hyperframes/`, `bundles/free-claude-code/`, `bundles/local-llms/` with idempotent OS-detecting installers (macOS + Linux). Separated from `adapters/` (instruction templates).
- **4 new install flags** in `install-universal.sh`:
  - `--with-video` (~120 MB: Node 22 + FFmpeg + hyperframes)
  - `--with-free-llm` (~5 GB: Ollama + qwen2.5-coder:7b + free-claude-code) — Claude Code only
  - `--with-near-opus` (~17 GB: llama.cpp + Qwen3.6-27B Q4_K_M) — Claude Code only, confirms first
  - `--full` — all of the above (~21 GB total)
- **9 new test files** — `test-canary.sh`, `test-switch-list.sh`, `canary-fixtures/{step1,step2,step3}.json`, plus skill verification harnesses.
- **README v2.2** — new pitches: "Your AI never runs out" (resilience framing for free-LLM), "Make videos with hyperframes" (below-fold halo product), "SuperAgent vs everything else" competitive table (Cursor / Cline / Aider / Copilot), expanded FAQ with privacy + context-preservation answers, `/render-stats --badge` for video-craft, "0 rate-limits hit" flex line.

### Changed
- **`hooks/superagent-tracker.sh`** — widened tool filter from Bash-only to include Read/Edit/Write/Grep/Glob (was missing the majority of session tokens). Adds synthetic token estimate per tool based on response size.
- **`bin/superagent-cost`** — added `local:<model>` price tier of $0 (markers: ollama, llamacpp, lmstudio, qwen, deepseek, minimax). Added `--json` flag for machine-readable output. Fixes the cost-meter deadlock that would have flatlined post-switch.
- **`skills/superagent/brain/rules.yaml`** — added `complexity:` field to every rule. Default = `moderate` when absent.
- **README.md** — full marketing rewrite. Hero stays as v2.1 opener with new subhead unifying all three pitches.

### Locked invariants
- `install.sh` MD5 = `bbb1ebc22cecf60106e33a25b001f130` (UNCHANGED — verified pre-merge)
- `CLAUDE.md` MD5 = `14485d2a80d452445c1f68e0b188254c` (UNCHANGED — verified pre-merge)
- All Claude Code surfaces (`skills/`, `agents/`, `hooks/superagent-tracker.sh` is widened but compatible, `bin/superagent-classify` is widened but top-level shape compatible) — additive only.

### Verification (all green)
- `test/test-classify.sh` 18/18 PASS
- `bench/run.sh` 20/20 PASS, AVG 1.000, HARD GATE PASS
- `test/test-canary.sh` 4/4 PASS
- `test/test-switch-list.sh` 3/3 PASS
- `superagent-compile --platform all` regenerates 7 platform adapters cleanly (now 17 skills, was 14)
- All new bash scripts `bash -n` clean
- Cursor templates at 3,496 chars (well under 12k cap)

### Engineering process notes
- Ran via `/superagent` with 4-engineer parallel review (skills, install, routing, marketing). Found 3 hard blockers (free-claude-code not on PyPI, fictional model IDs, cost-meter deadlock) before any code was written. All blockers fixed before implementation.

---

## v2.0.0 — 2026-04-24

The AI-brain release. SuperAgent is now a single-command router that reads your task, picks the right skill chain, and runs it — plus 10 new role-play skills imported and adapted from gstack.

### Added
- **`/superagent <task>`** — single-entrypoint AI router. Inline decision tree classifies the task, announces a skill chain, executes, logs.
- **Classifier** — `bin/superagent-classify`: regex-driven rules over `skills/superagent/brain/rules.yaml`, emits `{chain, hint}` JSON. Hint comes from prior successful routes (learning loop).
- **20-prompt bench** — `bench/prompts.jsonl` + `bench/run.sh` + `bench/score.sh` (ordered-LCS similarity, 0.85 threshold). HARD GATE: avg ≥ 0.90, fails ≤ 2.
- **CI bench gate** — `.github/workflows/bench.yml` runs on every PR that touches rules/classifier/bench.
- **7 imported role skills** — full-fidelity or compact, all gstack infra stripped:
  - `plan-ceo-review` (4-mode scope framework)
  - `plan-eng-review` (architecture lock-in)
  - `plan-design-review` (0-10 rubric, iterative)
  - `autoplan` (6 decision principles, CEO → design → eng orchestration)
  - `review` (6-point diff gate)
  - `investigate` (Iron Law, 4-phase root cause)
  - `ship` (20-step pipeline, bisectable commits)
- **3 native skills** — `office-hours` (6 forcing questions), `cso` (OWASP/STRIDE security audit), `learn` (per-project learnings jsonl).
- **Skill DAGs** — YAML chains under `skills/superagent/chains/` + `bin/superagent-chain` runner. Ships with `ship-v2` and `feature-build`.
- **`/fanout`** — parallel skill execution primitive via `dispatching-parallel-agents`.
- **Cost intelligence** — `bin/superagent-cost` converts token logs to $ by model (opus/sonnet/haiku), prints coach notes.
- **Stop hook auto-distill** — `hooks/superagent-distill.sh` captures corrections and writes them to `CLAUDE.md.superagent-proposed` (never mutates `CLAUDE.md` directly) + dual-writes to `~/.superagent/learnings/<hash>.jsonl`.
- **Context-rot gauge** — statusline warns at 300k tokens (Thariq threshold), shows plain gauge at 100k+.
- **`~/.superagent/` state root** — `{brain, bench, learnings, chains, cost, logs}` subdirs. Legacy `~/.claude/superagent-stats.json` auto-migrated.
- **ETHOS.md** — five guiding principles referenced by every skill.
- **`--local-only` install flag** — writes a marker at `~/.superagent/local-only` for hooks and tools to honor (privacy mode).
- **`superagent-brain` agent** rewritten as lightweight wake-up (loads mempalace context, hands off to `/superagent`).
- **13-skill install loop** + 4 `bin/` CLIs installed to `~/.local/bin/`.

### Changed
- `/superagent` skill was a stack activator; v2 makes it a task-routing entrypoint. v1 body preserved at `skills/superagent/SKILL.v1.md`.
- Bench scoring: exact-match replaced with ordered-LCS similarity (more robust to safe classifier permutations).

### Deferred to v2.1
- Deep state-path consolidation — v2.0 adds the new root and migration shim but leaves hooks' `~/.claude/superagent-stats.json` in place for backward compatibility.
- Deep full-text gstack adaptations for skills shipped compact in v2.0 (review, investigate, plan-eng-review, plan-design-review).

---

## [1.1.0] — 2026-04-22

### Added
- **webgl-craft skill** — Premium WebGL/3D creative web technique library
  - Five technique domains: Architecture, Shaders & 3D, Motion & Scroll, Interaction Surfaces, Pipeline & Performance
  - Six reference files distilled from Awwwards SOTY/SOTD teardowns (Igloo Inc, Lando Norris, Prometheus Fuels, Shopify Editions Winter '26)
  - Nine production-ready recipes: persistent canvas R3F, gravitational lensing shader (TSL), fluid cursor mask, MSDF text hero, scroll-uniform bridge, two-track frame budget, Barba-style transitions, AI terminal widget, audio-reactive gain
  - Auto-triggers on: Three.js, React Three Fiber, WebGL, shaders, GSAP ScrollTrigger, Lenis, Framer Motion, custom cursors, "cinematic", "Awwwards", "feels flat", and more
  - Installed to `~/.claude/skills/webgl-craft/` with `references/` and `recipes/` subdirs
- **install.sh Step 5b** — webgl-craft installed automatically as part of one-command setup
- **SuperAgent SKILL.md** — webgl-craft added to UI/UX roster table, master decision flow, and installation table
- **CHANGELOG.md** — this file

### Changed
- `install.sh` version banner updated to v1.1
- README rewritten with webgl-craft section, full skill reference table, and improved routing table

---

## [1.0.0] — 2026-04-17

### Added
- **superagent** — master routing skill + superagent-brain PROACTIVE agent
- **superpowers** — 20+ workflow skills (TDD, planning, debugging, reviews, git, security)
- **caveman** — ~75% token reduction communication mode
- **claude-mem** — cross-session memory + AST-level code search via tree-sitter
- **ui-ux-pro-max** — frontend design intelligence (50+ styles, 161 palettes, 57 font pairings, 161 product types)
- **graphify** — codebase → knowledge graph, 71.5x token reduction per query (Python/pipx)
- **mempalace** — local-first AI memory, 96.6% retrieval accuracy, no API key (Python/pipx)
- **token-stats skill** — `/token-stats` command with lifetime report and per-session breakdown
- **superagent-tracker.sh** — PostToolUse hook measuring real token savings per session
- **superagent-statusline.sh** — statusLine badge showing live compression ratio and total saved
- **install.sh** — one-command installer: plugins + Python tools + hooks + calibration + CLAUDE.md
- Calibration step: compression ratio measured from user's actual codebase, stored in `~/.claude/superagent-stats.json`
- Auto-indexing: mempalace indexes `~/.claude` and graphify builds skills knowledge graph on first install
