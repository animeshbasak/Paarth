<div align="center">

<img src="docs/media/hero-paarth.svg" alt="PAARTH — the routing brain that lives between your AI and your code" width="900" />

# PAARTH

**Proactive Agentic AI for Routing, Telemetry & Heuristics**

**Your AI coding assistant, with a memory, a seatbelt, and a budget.**

A free, open-source layer that installs *under* the AI tool you already use — Claude Code, Cursor, Copilot, and six others — and fixes what they all get wrong: forgetting your project between chats, running dangerous commands, and burning your token budget.

You keep working exactly as before. PAARTH works underneath.

[![Stars](https://img.shields.io/github/stars/animeshbasak/Paarth?style=social)](https://github.com/animeshbasak/Paarth)
[![Version](https://img.shields.io/badge/v4.1.0-shipped-blueviolet)](https://github.com/animeshbasak/Paarth/releases/tag/v4.1.0)
[![CI](https://github.com/animeshbasak/Paarth/actions/workflows/ci.yml/badge.svg)](https://github.com/animeshbasak/Paarth/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-MIT-lightgrey)](LICENSE)
[![Tests](https://img.shields.io/badge/tests-196%20green-brightgreen)](#receipts)
[![Bench](https://img.shields.io/badge/routing-59%2F59-brightgreen)](#receipts)

```bash
git clone https://github.com/animeshbasak/Paarth
bash PAARTH/install.sh
```

**[Quickstart](#quickstart)** · **[How it works](#how-it-works)** · **[Why PAARTH](#why-paarth)** · **[Receipts](#receipts)** · **[FAQ](#faq)** · **[Full reference →](docs/reference.md)**

</div>

---

## What you get

<img src="docs/media/routing-flow.svg" alt="You type 'fix the dark mode bug'. PAARTH optimizes the prompt, classifies it against 63 routing rules, and runs a proven chain: debugging, then TDD, then verification." width="900" />

Five jobs, all automatic after one install:

| | | |
|---|---|---|
| 🧭 | **Picks the right playbook** | Type `/paarth fix the dark mode bug` and your AI follows a proven debugging checklist instead of improvising. **56 skills**, chosen by a router that learns which ones work. |
| 🧠 | **Remembers** | Decisions and corrections survive between sessions *and between tools*. Ask "how do we round billing amounts?" next month, get the answer your team agreed on. |
| 🛑 | **Stops disasters** | A safety gate blocks `rm -rf`, force-pushes, database drops, and `.env` edits *before* they execute. |
| 💰 | **Watches your bill** | Real daily spend — every figure labelled *measured* or *estimated*, never a fake `$0.00` — tiered budget alerts, and automatic fallback to a free local model when you hit the 4 PM rate limit. |
| 🔌 | **One setup, nine tools** | Write your rules once; PAARTH compiles them natively for Claude Code, Cursor, Copilot, Gemini, Windsurf, Codex, Continue, Aider, and Antigravity. |

No server. No account. No telemetry. Every capability is a readable file on your machine — nothing is magic.

> **Is it for you?** If you use an AI coding tool more than an hour a day, yes. If you're happy re-explaining your project every morning and reviewing every shell command by hand, you don't need this.

---

## Quickstart

```bash
git clone https://github.com/animeshbasak/Paarth
cd PAARTH && bash install.sh                        # ~30s, ~120 MB, idempotent
```

Then, in your editor or any shell:

```bash
/paarth fix the dark mode bug                       # Claude Code: routes to a skill chain
paarth-classify "design the API for comments"       # same router, from any shell
paarth-cost today                                   # your real Anthropic spend
paarth-doctor                                       # verify the install + state file permissions
```

<details>
<summary><b>Multi-tool setup, and what to do if a command isn't found</b></summary>

<br>

`install-universal.sh` auto-detects Claude Code, Cursor, Copilot, Continue, Gemini, Windsurf, Codex, Aider, and Antigravity. Use `--list` to preview, `--platform <name>` to target one.

CLI tools install to `~/.local/bin/`. If `paarth-*` commands aren't found afterward, that directory isn't on your `PATH`:

```bash
export PATH="$HOME/.local/bin:$PATH"    # add to ~/.zshrc or ~/.bashrc
```

This matters more than it looks — the hooks locate their tools on `PATH`, and without it routing degrades **silently** to "no chain" rather than erroring. Confirm with `command -v paarth-classify`.

</details>

---

## The problem this fixes

You bought your AI coding tool. You like it. Then you started paying four hidden taxes:

1. **You wrote the same rules four times.** `CLAUDE.md`, `.cursorrules`, `.continue/rules/*.md`, `.github/copilot-instructions.md` — four files, drifting apart.
2. **Your AI re-reads the codebase every conversation.** Ask about last month's work in different words and keyword search finds *nothing* — 0% rediscovery on paraphrased queries without semantic recall (100% with it).
3. **At 4 PM you hit the rate limit,** and your free local model sits idle while you stare at "please wait 5 hours."
4. **Your AI runs `git push --force`** because you said "fix it and push." Or `rm -rf` on a directory it misread.

PAARTH removes all four: one config, one safety gate, one cost tracker, one local fallback, one persistent memory.

---

## How it works

PAARTH is a layer, not an app. It sits between you and your codebase and adds four things your tool doesn't ship:

```mermaid
flowchart TD
    A["You — a task in plain English"] --> B["Your AI tool<br/>Claude Code · Cursor · Copilot · +6"]
    B --> C{"PAARTH layer<br/>local files, no server"}
    C --> D["Router<br/>63 rules + learned patterns<br/>picks the skill chain"]
    C --> E["Safety gate<br/>blocks rm -rf, force-push,<br/>DROP, .env edits"]
    C --> F["Memory-OS<br/>decisions survive<br/>sessions and tools"]
    C --> G["Cost guard<br/>real spend + free<br/>local fallback"]
    D --> H[("Your codebase")]
    E --> H
    F --> H
    G --> H
```

The pieces, one line each:

- **Skills** — 56 playbooks; the source of truth. `paarth-compile` ships them to every platform natively.
- **Router** — reads intent, scores complexity, emits a chain as JSON. Chains that keep working get promoted into fast paths.
- **Hooks** — 9 lifecycle hooks on Claude Code; every other platform self-polices via the `paarth-safety` skill.
- **Agents** — **6 agents** (architect, coder, reviewer, security-architect, tester, brain) dispatched when a task is complex enough.
- **Memory-OS** — an MCP server backed by local SQLite, namespaced per repo, sanitized on write, decaying over time.

**[Full reference — all 33 CLI tools, every hook, every skill →](docs/reference.md)**

---

## Why PAARTH

**It's not another AI coding tool — it's the layer that makes the one you already use better.**

| Capability | Your AI tool alone | aider | Headroom *(compression)* | Memory MCPs *(Mem0, etc.)* | **PAARTH** |
|---|:---:|:---:|:---:|:---:|:---:|
| One config → every tool natively | ✗ | ✗ | ✗ | ✗ | ✅ |
| Plain-English task → auto skill chain | partial | ✗ | ✗ | ✗ | ✅ 63 rules + learning |
| Reversibility safety gate | ✗ | ✗ | ✗ | ✗ | ✅ harness hook |
| Cost tracking + free local fallback | ✗ | ✗ | ✗ | ✗ | ✅ |
| Persistent memory shared across tools | ✗ | ✗ | partial | ✅ (single tool) | ✅ |
| Semantic / paraphrase recall | ✗ | ✗ | ✗ | ✅ | ✅ hybrid RRF |
| Reversible context compression (in) | ✗ | ✗ | ✅ best-in-class | ✗ | ✅ CCR + SmartCrusher |
| Persistent knowledge graph | ✗ | ✗ | ✗ | ✗ | ✅ |
| 100% local · no telemetry | varies | ✅ | ✅ (local mode) | varies | ✅ |
| Every capability an inspectable file | ✗ | partial | ✗ | ✗ | ✅ |

> **The honest version.** Headroom compresses harder if compression is *all* you want. A memory SaaS may scale further for a large team. Your tool's editor UX is its own thing and PAARTH doesn't touch it. PAARTH's bet is **integration + ownership**: routing, safety, cost, memory, and a knowledge graph as one local, inspectable, no-phone-home layer — not five services to wire together and trust.

---

## Receipts

```
$ bash bench/run.sh
PROMPTS 59   PASS 59   FAIL 0   AVG 0.998
HARD GATE: PASS  (avg >= 0.90, fails <= 2)

$ ls test/test-*.sh | wc -l
86

$ paarth-aidefence list | wc -l
58           # injection + PII patterns
```

AIDefence tested on a 100-prompt corpus: **86% of attack prompts caught, 2% false-positive rate on benign code.** Memory-OS ships **196 pytest tests**; `paarth-memory bench` shows **0% → 100%** paraphrase rediscovery once hybrid recall is on.

Every PR runs the shell suite plus the memory tests on `ubuntu-latest` and `macos-latest`, plus the routing bench hard gate. Schema contracts back it: `paarth-validate` checks every skill, agent, and hook against `schemas/`, and `paarth-catalog --check` fails the build if the counts on this page drift from disk. [CI details →](docs/reference.md#ci-matrix)

---

## FAQ

<details>
<summary><b>I use Cursor, not Claude Code. Does this still help me?</b></summary>
<br>Yes. <code>paarth-compile</code> writes the same skills as Cursor <code>.mdc</code> rules, and the safety gate self-polices instead of hooking. Memory-OS registers into Cursor too.
</details>

<details>
<summary><b>Will PAARTH slow down my AI?</b></summary>
<br>No. Hooks add ~1–5 ms per tool call; the classifier runs in under 100 ms. Everything is local files.
</details>

<details>
<summary><b>Does PAARTH send anything to a server?</b></summary>
<br>No. Everything lives under <code>~/.paarth/</code> and <code>~/.claude/</code>. Memory is a local SQLite file. There is no account and no telemetry.
</details>

<details>
<summary><b>Does it change my code without asking?</b></summary>
<br>Only when you ask. AIDefence and Autopilot are default off; SPARC starts only when you run <code>sparc init</code>.
</details>

<details>
<summary><b>What if I hit my Anthropic limit?</b></summary>
<br>The cost tracker drops a flag at 90% of your daily budget, and <code>auto-fallback</code> proposes Opus → Sonnet → Haiku or hands off to a local model. See <a href="docs/reference.md#cost-guard">Cost guard</a>.
</details>

<details>
<summary><b>What's the catch?</b></summary>
<br>56 skills is a lot, and the learning curve is real. Start with <code>paarth-cost today</code> and the safety gate. Add <code>paarth-diff-risk</code> before a scary push. Add <code>sparc</code> when you build a real feature.
</details>

<details>
<summary><b>What does the name mean?</b></summary>
<br>Pārtha is Arjuna's name in the Mahabharata — the archer who never misses. The backronym, if you want it: <b>P</b>roactive <b>A</b>gentic <b>A</b>I for <b>R</b>outing, <b>T</b>elemetry &amp; <b>H</b>euristics.
</details>

---

## Credits

[Anthropic Claude Code](https://claude.com/claude-code) — the hook-and-skill harness this is built on · [Addy Osmani's agent-skills](https://github.com/addyosmani/agent-skills) — the 16 engineering skills in `agent-skills:*` · [HeyGen Hyperframes](https://github.com/heygen-com/hyperframes) — deterministic video pipeline · [Scrapling](https://github.com/D4Vinci/Scrapling), [Octogent](https://github.com/hesamsheikh/octogent), [jcode](https://github.com/1jehuang/jcode) — the v3.0 capstone upstreams · [Ruflo (claude-flow)](https://github.com/ruflo/claude-flow) — AIDefence pattern store reference · Income pack sources: [ATTRIBUTION.md](docs/ATTRIBUTION.md)

**Roadmap:** team memory (git-synced, encrypted) · vector-on-by-default decision · Copilot/Antigravity graduation · Windows support. [Details →](docs/reference.md)

## License

MIT. See [LICENSE](LICENSE).
