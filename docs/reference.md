# PAARTH — Full reference

Every capability, every file. If you're new, start with the [README](../README.md) — this page is the manual you come back to.

[Skills](#skills) · [CLI tools](#cli-tools) · [Agents](#specialist-agents) · [Hooks](#hooks) · [Memory-OS](#memory-os) · [Routing brain](#the-routing-brain) · [Token savings](#how-it-saves-tokens) · [Cost guard](#cost-guard) · [Org policy](#org-policy) · [Platforms](#platform-support) · [Bundles](#optional-bundles) · [Layout](#where-things-live) · [Versions](#version-history)

---

## Skills

Skills are the source of truth. The classifier composes them into chains; `paarth-compile` ships them to every platform. 56 skills, grouped:

**Routing & meta** — `paarth` (master entrypoint) · `paarth-learn-loop` (pattern promotion/decay) · `paarth-safety` (reversibility gate) · `paarth-switch` (model control) · `fable-parity` (top-tier discipline on cheaper models) · `dynamic-skills` (hot-reload) · `fanout` (parallel skills)

**Planning & review** — `autoplan` (product→design→eng) · `plan-ceo-review` · `plan-design-review` · `plan-eng-review` · `review` (6-point gate) · `sparc` (5-phase methodology) · `office-hours` (6 YC questions) · `investigate` (root-cause) · `pre-build-clarity` (surface ambiguities before any build prompt is written)

**Security & observability** — `cso` (OWASP/STRIDE/secrets) · `aidefence` (prompt-injection + PII) · `observability` (spans, metrics, anomalies)

**Quality flywheel** — `skill-comply` (are skills actually *obeyed*? grades a skill against 3 generated scenarios) · `skill-stocktake` (corpus audit: frontmatter, dead cross-refs, overlap, staleness)

**Cost & model management** — `cost-budget` · `auto-fallback` · `free-llm` · `token-stats`

**Dev tooling** — `ship` · `testgen` · `diff-risk` · `agent-pool` · `bench` · `learn` · `autopilot` · `scraping`

**Creative / front-end** — `framer-motion` · `webgl-craft` · `video-craft`

> Plus the bundled `agent-skills:*` namespace — 16 step-by-step engineering skills credited to Addy Osmani's [agent-skills](https://github.com/addyosmani/agent-skills).

### Income pack

20 `income:*` skills, curated from the community ecosystem (license-gated, injection-screened, pinned SHAs — see [ATTRIBUTION](ATTRIBUTION.md)):

- **Marketing** (10): `cold-email` · `copywriting` · `seo-audit` · `programmatic-seo` · `cro` · `pricing` · `social-content` · `product-launch` · `email-marketing` · `paid-ads`
- **Sales**: `sales-outreach` · **Startup**: `validate-idea` · `growth` · `investor-pitch` · `gtm-strategy` · **Creator**: `youtube-strategy` · `linkedin-content`
- **Dev income** (first-party): `freelance-proposals` · `productized-service` · `mvp-scope`

---

## CLI tools

33 command-line tools, each a real executable installed to `~/.local/bin/`.

> If a `paarth-*` command isn't found after install, `~/.local/bin` isn't on your `PATH`. Add `export PATH="$HOME/.local/bin:$PATH"` to your shell profile — `install.sh` warns about this but cannot edit your profile for you.

### Routing, learning & orchestration
| Tool | What it does |
|---|---|
| `paarth-classify` | Routes a task string → JSON skill chain + complexity + hint. The brain. |
| `paarth-optimize` | Brain step 0 — rewrites a raw prompt into a tight directive before classify/dispatch. |
| `paarth-chain <name>` | Prints the ordered steps of a named YAML chain. |
| `paarth-compile` | Rewrites `skills/` into every platform's native format. |
| `paarth-patterns` | Learning-loop store: `list` · `promote` · `decay` · `protect` · `prune`. |
| `paarth-capture` | Distills each session transcript into memory-os entries from the Stop hook. |
| `paarth-oneshot` | Computes your one-shot rate — % of tasks finished on the first attempt. |
| `paarth-reload` | Mirrors repo skills into `~/.claude/skills/` for hot pickup. |
| `paarth-pool` | Orchestrate parallel Claude Code sessions: `spawn` · `list` · `tag` · `kill` · `status`. |

### Quality, safety & shipping
| Tool | What it does |
|---|---|
| `paarth-diff-risk` | Per-diff impact: low/medium/high/critical + 5 risk flags + CODEOWNERS suggestion. |
| `paarth-ship <base>` | Full pipeline: rebase → test → audit → review → version bump → CHANGELOG → push → PR. |
| `paarth-sparc` | 5-phase gated methodology: `init` · `gate` · `advance` · `report` · `status`. |
| `paarth-testgen` | Coverage gap detection: `scan` · `gap --top N` · `suggest <file>`. |
| `paarth-aidefence` | Prompt injection + PII scanner over 58 patterns. |
| `paarth-validate` | Schema-validates every `SKILL.md`, agent, and `hooks.json` against `schemas/`. CI gate. |
| `paarth-shield` | Self-scan security auditor — out-of-repo hook paths, secrets in tracked files, over-broad grants. |
| `paarth-catalog` | Counts skills/agents on disk; `--check` fails CI on README count drift, `--write` fixes it. |

### Install integrity
| Tool | What it does |
|---|---|
| `paarth-install-state` | Manifest-driven install fingerprint: `adopt` · `doctor` · `repair`. Knows what PAARTH put where. |
| `paarth-doctor` | Diagnoses drift between the repo and your install, and audits `~/.paarth` permissions (files `0600`, dirs `0700`). `--fix-perms` repairs the drift it reports — `chmod` only, never deletes. `--json`. |
| `paarth-repair` | Wrapper for `install-state repair` — restores drifted or missing installed files. |

### Autonomy & data
| Tool | What it does |
|---|---|
| `paarth-autopilot` | Unattended loop: `enable` · `status` · `tasks` · `predict` · `iter`. |
| `paarth-learn` | Per-project learnings diary: `add` · `list` · `search`. |
| `paarth-scrape` | Scrapling wrapper for protected pages: `install` · `fetch` · `browser` · `status`. |

### Observability
| Tool | What it does |
|---|---|
| `paarth-trace <traceId>` | Builds the parent-child span tree, flags the p95 bottleneck. |
| `paarth-metrics [today\|week\|all]` | Aggregates counter/gauge/histogram metrics with p50/p95/p99 + anomaly flags. |
| `paarth-obs` | Low-level emitter for spans + metrics (used by the hooks). |
| `paarth-obs-rotate` | Daily-rotates observability logs, prunes anything older than 30 days. |
| `paarth-report` | One-page pilot report from local telemetry. Markdown or `--json`. |

Cost & model tools (`paarth-cost`, `paarth-cost-alerts`, `paarth-switch`, `paarth-verbosity`) are under [Cost guard](#cost-guard); `paarth-org-policy` under [Org policy](#org-policy); `paarth-memory-mcp` under [Memory-OS](#memory-os).

---

## Specialist agents

The classifier dispatches these named personas automatically when a task is complex enough. 6 agents, each with its own scoped safety hook.

| Agent | Role | Triggers on |
|---|---|---|
| `architect` | Designs APIs, module boundaries, DDD | "design API", "system architecture" |
| `coder` | Implements features, refactors, debugs | "implement", "refactor", "fix the X" |
| `reviewer` | Pre-merge diff gate | "review code", "audit PR" |
| `security-architect` | Threat models, STRIDE | "threat model", "security review" |
| `tester` | Writes unit/integration/e2e tests, TDD | "write tests", "coverage", "TDD" |
| `paarth-brain` | The routing brain — proactively picks the chain | any build / fix / explore / design / review / ship task |

---

## Hooks

9 lifecycle hooks. On Claude Code these are real harness hooks firing across the full session lifecycle; on every other platform the same logic self-polices via the matching skill.

| Lifecycle event | Hook | What it does |
|---|---|---|
| `SessionStart` | `paarth-session-start.py` | Inits session state, primes memory, emits the route header. |
| `UserPromptSubmit` | `paarth-prompt-submit.py` | Classifies the prompt, runs AIDefence, attaches the chain. |
| `PreToolUse` | `paarth-safety.py` | The reversibility gate — blocks `rm -rf`, `push --force`, `DROP`, `.env` edits. |
| `PostToolUse` | `paarth-tracker.sh` | Emits a span + token metric on every tool call. |
| `PermissionRequest` | `paarth-permission.py` | Advisory overlay on permission prompts. |
| `PreCompact` | `paarth-precompact.py` | Marks the compaction boundary, checkpoints state. |
| `Stop` | `paarth-distill.sh` | Distills patterns, updates routes, rotates observability logs. |
| `SubagentStop` | `paarth-subagent-stop.py` | Tracks subagent outcomes, applies the safety gate to dispatches. |
| `Notification` | `paarth-notification.py` | Formats rich notifications (cost alerts, pattern promotions, traces). |

Helper scripts (`paarth-statusline.sh`, `paarth-limit-watch.sh`, `paarth-state-init.sh`) drive the status line, cost watchdog, and first-run scaffolding.

> Hooks find their CLI tools on `PATH`. If `~/.local/bin` is missing from `PATH`, hooks degrade **silently** — routing falls back to "no chain" with no error. `paarth-doctor` checks file presence, not `PATH` reachability, so verify with `command -v paarth-classify`.

---

## Memory-OS

`paarth-memory-mcp` is the MCP server so your AI remembers decisions across sessions instead of re-discovering them every conversation.

```bash
memory_write("We switched billing rounding to banker's rounding — finance signed off", kind="decision")
memory_recall("how do we round billing amounts?")
# → "banker's rounding — finance signed off (decision, 6 days ago)"
```

9 MCP tools — *Memory:* `memory_recall` · `memory_write` · `memory_list` · `memory_pin` · `memory_forget` · `memory_retrieve` (pulls back the original of any compressed/cached content — see [CCR](#how-it-saves-tokens)). *Knowledge graph:* `graph_ingest` · `graph_query` · `graph_neighbors`.

- **Namespaced per git-root** — projects never leak into each other; a `__global__` namespace holds cross-project facts.
- **Sanitized on write** — prompt-injection and PII patterns are stripped before anything is persisted.
- **Decay + consolidation** — entries older than 90 days *and* idle 30+ days archive; near-duplicates (cosine ≥0.92) dedupe; a cron installs weekly decay.
- **Ground Truth Hierarchy** — recalled memory is injected *above* training data.
- **Hybrid vector recall** — opt-in via `PAARTH_MEMORY_VECTOR=on`, blends FTS keyword ranking with embedding cosine (reciprocal rank fusion). Local-first (Ollama → OpenRouter).
- **One memory, every tool** — registers into Claude Code, Cursor, and Gemini CLI today; Copilot + Antigravity experimental. [Track the rollout →](plans/2026-06-03-memory-os-integration.md)

Storage: `~/.paarth/memory-os/memory.db` (SQLite + FTS5), overridable via `PAARTH_MEMORY_HOME`. 196 pytest tests cover schema, decay, semantic dedup, migration, hybrid recall, telemetry, security regressions, and the compression/graph additions. `paarth-memory bench` replays a fixture corpus: **0% FTS-only → 100% hybrid** paraphrase rediscovery. Setup: [memory-os-quickstart.md](memory-os-quickstart.md).

---

## The routing brain

You type a task in plain English. The classifier (`bin/paarth-classify`) reads the intent, scores complexity, and emits a skill chain as JSON.

```bash
$ paarth-classify "fix the dark mode bug"
→ debugging → TDD → verification

$ paarth-classify "scrape this Cloudflare-protected page"
→ scraping   (Scrapling under the hood)
```

### Prompt optimization
Before anything is classified, `bin/paarth-optimize` (brain step 0) rewrites the raw prompt into a tight directive — filler stripped, rambling multi-ask prompts split into numbered steps. Deterministic, no API call, runs inside `UserPromptSubmit`. Kill switch: `PAARTH_OPTIMIZE=0`.

### Routing rules
63 routing rules (`skills/paarth/brain/rules.yaml`) map task signals to chains. `mempalace-wake` always runs first; `verification-before-completion` always runs last on build tasks.

### The learning loop
Every successful chain logs to `~/.paarth/brain/routes.jsonl`. When the same chain succeeds repeatedly, `paarth-patterns promote` lifts it into `patterns.jsonl`, and the classifier reads patterns *before* static rules — short-circuiting future runs, failure-aware by chain.

---

## How it saves tokens

Memory stops your AI re-discovering *decisions*; these four pieces stop it wasting tokens on *content* and *re-derivation* — all local-first, all reversible.

**CCR & SmartCrusher (compression in).** Bulky tool output is dropped from context but cached by content hash, leaving a tiny sentinel (`ccr:<hash>:<count>`); `memory_retrieve(token)` gets it back on demand — lossy in context, lossless on request, TTL-bounded. SmartCrusher scores each row of near-identical JSON by field-rarity and outlier z-score, keeps the signal, folds the rest into one CCR sentinel — still valid JSON, still reversible.

**Verbosity shaper (compression out).** `paarth-verbosity` reads your behavioral signals (interrupt/halt rate) and recommends a terseness level 0–5, trimming what the model *writes back*.

**Knowledge graph.** `graph_ingest` parses a `graphify` output into `entities` + `triples` (confidence-typed, temporal provenance), dedupes at cosine ≥0.92, and `graph_query` returns matching entities **plus their relations**, RRF-blended with text recall — so "how does auth work?" returns the entity, what calls it, and the prior decision about it, not just a text snippet.

### Injection budget
A hard token budget caps every hook injection (`PAARTH_INJECT_BUDGET_TOKENS`); drops are logged as measurable savings instead of silently truncating.

### Session auto-capture
Every session is distilled into memory-os entries (summary, decisions, corrections) by the Stop hook — rule-based, API-free, upserted per session via `paarth-capture`. Memory grows without a human writing it down.

---

## Cost guard

| Tool | What it does |
|---|---|
| `paarth-cost [today\|week\|all]` | Real Anthropic spend, grouped by model, with a coach note. Every figure carries its provenance — **measured** (real token counts), **estimated** (named approximation), or **unavailable** (absent, never rendered as `$0.00`). `--json`. |
| `paarth-cost-alerts` | Fires tiered budget alerts; drops `auto-downgrade.flag` near the limit. |
| `paarth-switch` | Swap the active LLM backend: `list` · `to <model>` · `back` · `canary` · `status` · `auto on\|off`. |
| `paarth-verbosity` | Output-token shaper (see [How it saves tokens](#how-it-saves-tokens)). |

At 90% of budget, `auto-fallback` proposes Opus → Sonnet → Haiku, or hands off to a local model via the `free-claude-code` proxy on port 18082.

---

## Org policy

`paarth-org-policy` (`show` · `set` · `check`) — one file, `~/.paarth/org-policy.json`, caps spend, limits which model tiers are allowed, and redacts project names from shared reports. `check` is the gate the safety hook and `paarth-report --org-policy` call: spend vs. the org budget cap, off-policy model calls, redacted per-project spend.

---

## Platform support

`bin/paarth-compile` rewrites the same skills into each platform's native format. Hooks fire on Claude Code; every other platform self-polices via the `paarth-safety` skill. 9 IDE adapters live under `adapters/` (plus `_shared/memory-os-lib.sh`).

| | Claude Code | Cursor | Codex | Copilot | Continue | Windsurf | Gemini | Aider | Antigravity |
|---|---|---|---|---|---|---|---|---|---|
| **Skills routed** | 56 | `.mdc` | `AGENTS.md` | inline | rules | rules | skills | `CONVENTIONS.md` | rules |
| **Safety** | 9 hooks | self-polices | self-polices | self-polices | self-polices | self-polices | self-polices | self-polices | self-polices |
| **Learning loop** | ✅ | reads store | reads store | reads store | reads store | reads store | reads store | reads store | reads store |
| **Cost tracker** | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| **Memory-OS** | ✅ | ✅ | — | exp. | — | — | ✅ | — | exp. |

The universal installer auto-detects which tools you have. **Slash commands** (Claude Code, 9): `/paarth` · `/sparc` · `/testgen` · `/diff-risk` (`/jujutsu` legacy alias) · `/aidefence` · `/autopilot` · `/observe` · `/paarth-switch`.

---

## Optional bundles

Heavier capabilities ship as opt-in bundles so the base install stays ~120 MB:

- **`free-claude-code`** — a transparent proxy on port `18082` routing Claude Code through free/local models (Ollama, qwen-coder, DeepSeek, llama.cpp).
- **`hyperframes`** — the deterministic HTML→MP4 video pipeline behind `video-craft` (Node 22+, FFmpeg).
- **`local-llms`** — one-command installers for Ollama (`qwen2.5-coder`) and llama.cpp (Qwen3 Q4).

Enable at install time: `bash install-universal.sh --with-video --with-free-llm --with-near-opus`.

---

## Where things live

```
PAARTH/
├── bin/            33 CLI tools + the memory-os MCP server (installed to ~/.local/bin/)
├── skills/         56 skills (the source of truth)
├── agents/         6 specialist agent personas
├── hooks/          9 Claude Code lifecycle hooks (+ 3 helper scripts)
├── adapters/       9 IDE rule generators + _shared memory-os lib
├── commands/       9 slash-command dispatchers
├── schemas/        5 JSON Schemas — skill · agent · hooks · manifest · install-state
├── manifests/      install-modules.json — what gets installed where
├── rules/core/     5 portable policy docs (safety · honesty · discipline · memory · prompt-defense)
├── docs/           ATTRIBUTION · DEPRECATION policy · design notes
├── architecture/   archive/ — recon docs for explored-and-archived designs
├── bench/          59-prompt routing accuracy harness
├── bundles/        optional: free-claude-code · hyperframes · local-llms
├── test/           bash + python smoke/unit suites
└── install.sh      one-command install
```

After install:

```
~/.paarth/
├── brain/          routing decisions + learned patterns
├── cost/           per-tool token logs + budget config + alerts
├── learnings/      distilled corrections per project
├── obs/            span and metric logs
├── memory-os/      memory.db — persistent cross-session memory (FTS5, namespaced per repo)
└── …               one subdir per opt-in feature
```

---

## CI matrix

Every PR runs the shell suite (`test/run-ci.py`, the parallel runner behind `npm test`) + 196 memory tests on `ubuntu-latest` and `macos-latest`, plus the routing bench hard gate, via `.github/workflows/ci.yml` and `bench.yml`.

Schema contracts back it: `paarth-validate` checks every skill, agent, and hook file against `schemas/`, and `paarth-catalog --check` fails the build if the counts in the README drift from disk. Removals follow [DEPRECATION.md](DEPRECATION.md).

---

## Roadmap

1. **Team memory** — an opt-in shared namespace synced through git (encrypted), so a team's decisions compound the way an individual's do.
2. **Vector-on-by-default decision** — once `bench --real` data accumulates across machines, decide whether semantic recall ships enabled.
3. **Copilot/Antigravity graduation** — both adapters are experimental pending upstream MCP support; revisit quarterly.
4. **Windows support** — `cron_install` and the shell adapters assume POSIX; the Python server is already portable.

**Explored and archived:** a gateway-backed `omni` backend (OmniRoute Phase 1A). Archived to branch `spike/omniroute-1a` rather than merged — PAARTH routes tasks, it does not operate a gateway process. The durable findings, and what a native router should reuse from them, are in [OMNIROUTE-LESSONS.md](OMNIROUTE-LESSONS.md).

---

## Version history

| Release | What it means for you |
|---|---|
| [**v1.0 / v1.1**](../CHANGELOG.md) (Apr 2026) | The first router + compile-to-every-tool foundation. |
| [**v2.0 / v2.2**](../CHANGELOG.md) (Apr 2026) | Skill expansion, adapters, and the MCP baseline. |
| [**v2.4 Wave 1**](../CHANGELOG.md#v240--2026-05-09-wave-1-foundation) | The classifier remembers what worked. Cost tracker + safety gate ship. |
| [**v2.5 Wave 2**](../CHANGELOG.md#v250--2026-05-12-wave-2-autonomous--safe) | Prompt-injection scanner, five personas, session observability, autopilot. |
| [**v2.6 Wave 3**](../CHANGELOG.md#v260--2026-05-13-wave-3-methodology--quality) | SPARC 5-phase pipeline, coverage gap detection, per-diff risk scoring. |
| [**v3.0 Capstone**](https://github.com/animeshbasak/Paarth/releases/tag/v3.0.0) | Scrapling / Octogent / jcode distilled into native skills. |
| [**v3.1 Memory-OS**](../CHANGELOG.md) (Jun 2026) | One persistent memory across every tool. Hybrid semantic recall, decay + dedup, security-hardened MCP boundary. |
| [**v3.2 Context efficiency**](../CHANGELOG.md) (Jun 2026) | CCR reversible compression, SmartCrusher, persistent knowledge graph, `paarth-verbosity`. |
| [**v3.3 The brain learns**](../CHANGELOG.md) (Jul 2026) | Routes promote to patterns by chain (failure-aware); learned chains route immediately. Hook injection token budget. |
| [**v3.4 Session auto-capture**](../CHANGELOG.md) (Jul 2026) | Every session distilled into memory-os entries by the Stop hook — rule-based, API-free. |
| [**v3.5 CI matrix**](../CHANGELOG.md) (Jul 2026) | Shell suite + 196 memory tests on ubuntu/macos, and the routing bench hard gate, run on every PR. |
| [**v3.6 Income pack**](../CHANGELOG.md) (Jul 2026) | 20 `income:*` skills — marketing, sales, startup, creator, and a dev income trio. [Provenance →](ATTRIBUTION.md) |
| [**v4.0 PAARTH**](../CHANGELOG.md#v400--2026-07-04-paarth--the-rebrand) (Jul 2026) | PAARTH rebrand — full clean rename (`superagent-*`→`paarth-*`, no aliases), new hero, README overhaul. |
| [**v4.1 Honest numbers**](../CHANGELOG.md#v410--2026-08-04-honest-numbers-tighter-state) (Aug 2026) | Costs carry their provenance instead of showing a fake `$0.00`; `paarth-doctor` audits and repairs `~/.paarth` permissions; the OmniRoute gateway design is archived with its lessons. |
