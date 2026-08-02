# PAARTH — Full reference

Every capability, every file. If you're new, start with the [README](../README.md) — this page is the manual you come back to.

`install.sh` packages the OmniRoute runtime at `~/.local/share/paarth/adapters/omniroute` so the installed CLIs and SessionStart hook do not depend on a source checkout.

[Skills](#skills) · [CLI tools](#cli-tools) · [Agents](#specialist-agents) · [Hooks](#hooks) · [Memory-OS](#memory-os) · [Routing brain](#the-routing-brain) · [Token savings](#how-it-saves-tokens) · [Cost guard](#cost-guard) · [OmniRoute](#omniroute-integration) · [Org policy](#org-policy) · [Platforms](#platform-support) · [Bundles](#optional-bundles) · [Layout](#where-things-live) · [Versions](#version-history)

---

## Skills

Skills are the source of truth. The classifier composes them into chains; `paarth-compile` ships them to every platform. 57 skills, grouped:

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

35 command-line tools, each a real executable installed to `~/.local/bin/`.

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
| `paarth-doctor` | Wrapper for `install-state doctor` — diagnoses drift between the repo and your install. |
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
| `paarth-cost [today\|week\|all]` | Real Anthropic spend, grouped by model, with a coach note. `--json`. |
| `paarth-cost-alerts` | Fires tiered budget alerts; drops `auto-downgrade.flag` near the limit. |
| `paarth-switch` | Swap the active LLM backend: `list` · `to <model\|omni>` · `back` · `canary` · `status` · `env` · `auto on\|off`. |
| `paarth-verbosity` | Output-token shaper (see [How it saves tokens](#how-it-saves-tokens)). |

At 90% of budget, `auto-fallback` proposes Opus → Sonnet → Haiku, or hands off to a local model via the `free-claude-code` proxy on port 18082.

---

## OmniRoute Integration

Phase 1A adds `omni` as a third `paarth-switch` backend mode, alongside the existing `anthropic` and `local` modes. In `omni` mode, Claude Code talks to a locally-run OmniRoute gateway instead of directly to Anthropic — the gateway holds a provider ladder (subscription → API key → free cloud coders → local Ollama) and falls through to the next rung only when the one above becomes unavailable, giving Claude Code a "never-stop" floor instead of a single point of failure. `paarth-switch`'s existing file-presence mode detection is extended with one sentinel file (`~/.paarth/omni/enabled`), not a new enum value.

**I2 replay-honesty guarantee.** OmniRoute's SSE replay behavior is configured to satisfy invariant I2 (`architecture/HLD-omniroute.md` §2, gate G1 — **PASS**), whose public guarantee reads exactly:

> *While the gateway is healthy: retryable provider failures detected before response streaming begins are handled transparently through the ladder. Once any response bytes or tool-use blocks have reached Claude Code, a provider failure surfaces as a failed turn and is never silently replayed. If the gateway process dies, the singleton supervisor restores it on the same endpoint and running sessions resume on their next request; if restoration fails, sessions are degraded until relaunch. At launch, `paarth-code` walks the ladder. Nothing fails silently. The only unrecoverable state is no gateway + no internet + no local model.*

Concretely: `STREAM_RECOVERY_ENABLED` holds the opening SSE window for 750ms (a genuine pre-commit boundary) and retries invisibly only within that window; the separate `STREAM_RECOVERY_MIDSTREAM_ENABLED` flag — the only path to any post-commit retry — is forced `false`.

**I3 — `paarth-code` is the only supported launcher in omni mode.** `paarth-switch env` remains available for debugging but prints `UNMANAGED LAUNCH: no supervision, no session registration, no fallback ladder, no budget enforcement.` when used in omni mode — never use it as an omni-mode launch path.

### Setup prerequisites

- The L2 "free" providers (`qoder`, `zai`, `zai-web`, `cerebras`, `deepseek`) require **real API keys** despite the "free" label. Configure their connections and exact model ids in `~/.paarth/omni/config.json`; Phase 1A deliberately refuses to provision while any required `provider_models` value is still `REPLACE_ME`. At runtime, `ensure-ready.sh` also blocks activation when every configured connection is inactive/quota-blocked or every matching catalog model lacks tool calling.
- L3 (the offline floor) requires **Ollama genuinely running locally** — the `ollama-local` provider, pointed at `http://localhost:11434/v1`. This is distinct from the similarly-named `g4f-ollama`, which is a rate-limited (5 req/min), third-party **hosted** gateway to Ollama via g4f.space — not a connection to your own machine. Using `g4f-ollama` for L3 would silently break the offline-floor guarantee the first time that third party's free tier is exhausted or unreachable. (This corrects an earlier, incorrect assumption from a 2026-07-30 recon note, superseded 2026-08-01 — see `architecture/HLD-omniroute.md` §3, conflict #4, if cross-referencing old notes.)
- OmniRoute 3.8.49 requires Node `>=22.22.2 <23` or `>=24 <27`; the installer pins the verified executable for both the CLI and its spawned server. Paarth keeps this gateway's database, generated secrets, environment, and sidecar sockets isolated under `~/.paarth/omni/`. Defaults are API `20128`, embed WebSocket `21131`, and live WebSocket `21132`; override them with `PAARTH_OMNI_PORT`, `PAARTH_OMNI_EMBED_WS_PORT`, and `PAARTH_OMNI_LIVE_WS_PORT` before running the adapter installer. All three must be distinct.

### Basic usage

```bash
paarth-switch to omni       # requires personal-device attestation; refuses on
                             # an employer-managed machine
paarth-omni up               # start/rejoin supervisor, wait for gateway reachability,
                              # provision idempotently, then require full readiness
paarth-omni status            # gateway/readiness, alias resolution, route,
                               # live session count, supervisor state
paarth-omni doctor            # full diagnostic checklist, exit code = failure count
paarth-omni combo cheap|dev   # live-repoint the paarth-active alias, no relaunch needed
paarth-omni down [--force]    # stop supervisor+gateway; refuses with live
                               # sessions unless --force
paarth-switch env             # debug-only unmanaged exports; never exports
                               # the manage-scoped routing credential
```

`paarth-code` — not a raw `claude` invocation — is the required launcher in omni mode: it runs the gateway readiness check, registers the session, and injects `PAARTH_SESSION_ID`/`PAARTH_BACKEND`/`ANTHROPIC_CUSTOM_HEADERS` before `exec`-ing `claude`. Launching `claude` directly skips all of that.

### Known honesty limitations

These are deliberate, documented tradeoffs — not bugs waiting to be fixed:

- **`paarth-omni spend` always reports "unavailable".** OmniRoute's usage API has no timezone-scoped, per-day-per-combo query — no single route joins a specific combo/connection to a specific day at once. Reporting a number here would be a fabricated estimate presented as measured fact, so `paarth-omni spend` states the unavailability and the reason instead.
- **The statusline never shows per-session data, only a global summary.** OmniRoute reads `X-Session-Id` for routing/session-affinity, but the header that reaches usage telemetry is the deliberately distinct `X-OmniRoute-Session-Id`, persisted to `call_logs.session_tag` — and no usage API route currently exposes that as a queryable filter, regardless of which header is sent. The statusline honestly shows `last global:`, never a fabricated per-session figure.

### Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Gateway shows `DOWN` in `status` | Gateway process not responding on its port | Run `paarth-omni doctor` for the specific failing check |
| Unauthenticated `/api/health` returns HTTP 401 / `AUTH_001` | API-key enforcement is active; this still proves the process is reachable | Use `paarth-omni doctor` for the authenticated readiness result; do not disable `REQUIRE_API_KEY` |
| `up` reports unresolved `provider_models` | The dedicated OmniRoute database has no authenticated provider/model mapping yet | Authenticate the required providers in the dashboard, copy exact tool-capable model ids from the authenticated catalog into `~/.paarth/omni/config.json`, then rerun `paarth-omni up` |
| Gateway log reports ports 20131/20132 already in use | An older config predates dedicated sidecar ports or another process owns them | Rerun `adapters/omniroute/install.sh` to reconcile defaults, or set distinct `PAARTH_OMNI_EMBED_WS_PORT` / `PAARTH_OMNI_LIVE_WS_PORT` values |
| `doctor`/`ensure-ready` reports `alias_shadowed` | A higher-priority `model_combo_mappings` pattern is intercepting `paarth-active` before it's reached | Inspect mappings directly via the OmniRoute dashboard/CLI, in priority order |
| `doctor`/`ensure-ready` reports `alias_misrouted` | The `paarth-active` mapping resolves, but points at the wrong combo | Repoint via `paarth-omni combo cheap\|dev`, or inspect the mapping directly |
| `status` shows `restart_cap: REACHED` | Too many supervisor restarts in the last hour | Wait for the `next_retry_at` shown in `status`, or run `paarth-omni up` after explicit repair to reset the cap |
| `status` shows `gateway: FORCE-STOPPED (shutdown marker present)` | `paarth-omni down` was run (or force-stopped), or a later `up` failed readiness | Run `paarth-omni up` after fixing the reported prerequisite. A process-bound startup marker permits that attempt; the shutdown marker is cleared only after readiness passes |

---

## Org policy

`paarth-org-policy` (`show` · `set` · `check`) — one file, `~/.paarth/org-policy.json`, caps spend, limits which model tiers are allowed, and redacts project names from shared reports. `check` is the gate the safety hook and `paarth-report --org-policy` call: spend vs. the org budget cap, off-policy model calls, redacted per-project spend.

---

## Platform support

`bin/paarth-compile` rewrites the same skills into each platform's native format. Hooks fire on Claude Code; every other platform self-polices via the `paarth-safety` skill. 9 IDE adapters live under `adapters/` (plus `_shared/memory-os-lib.sh`).

| | Claude Code | Cursor | Codex | Copilot | Continue | Windsurf | Gemini | Aider | Antigravity |
|---|---|---|---|---|---|---|---|---|---|
| **Skills routed** | 57 | `.mdc` | `AGENTS.md` | inline | rules | rules | skills | `CONVENTIONS.md` | rules |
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
├── bin/            35 CLI tools + the memory-os MCP server (installed to ~/.local/bin/)
├── skills/         57 skills (the source of truth)
├── agents/         6 specialist agent personas
├── hooks/          9 Claude Code lifecycle hooks (+ 3 helper scripts)
├── adapters/       9 IDE rule generators + _shared memory-os lib + OmniRoute runtime
├── commands/       9 slash-command dispatchers
├── schemas/        5 JSON Schemas — skill · agent · hooks · manifest · install-state
├── manifests/      install-modules.json — what gets installed where
├── rules/core/     5 portable policy docs (safety · honesty · discipline · memory · prompt-defense)
├── docs/           ATTRIBUTION · DEPRECATION policy · design notes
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
5. **OmniRoute Phase 1B/2** — Phase 1A ships flat `priority`-strategy combos for `paarth-dev`/`paarth-cheap`. OmniRoute natively supports nested combos (`compositeTiers`/`fallbackTier`) and a `context-optimized` routing strategy — both confirmed available, not just planned — but Phase 1A deliberately defers using them for simplicity on the first ship; that richer nested/context-fit routing is Phase 2, not a limitation of OmniRoute itself. Phase 1B (budget automation, hooking into the existing `paarth-cost-alerts` brake) requires its own approval and a one-real-working-day-live gate on Phase 1A first.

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
