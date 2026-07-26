---
name: pre-build-clarity
description: >
  Run this skill BEFORE writing any Antigravity/Bolt/v0/Cursor build prompt or
  starting any new project or major feature for Animesh Basak. Triggers include:
  "let's build X", "write a prompt for X", "start the project", "create a new app",
  "add this feature", "revamp this section", "fix this", "upgrade this".
  The goal is to surface all ambiguities, decisions, and visual alignment gaps
  BEFORE a single line of code is written — preventing the core failure mode of
  "I waited for the build to finish and it's not what I wanted."
  Also contains the complete current state of all Animesh's active projects
  so Claude never references stale data. Last updated: July 2026 (synced from
  animeshbasak.com + getlakshya.animeshbasak.com live).
metadata:
  origin: paarth
  status: active
---

# Pre-Build Clarity Protocol — Animesh Basak

> **Source of truth:** animeshbasak.com (portfolio) and getlakshya.animeshbasak.com
> (flagship product). When this file and the live sites disagree, the live sites win —
> re-sync this file. Last live sync: July 2026.

---

## WHO: Animesh Basak

**Role:** Lead Engineer, Airtel Digital Ltd. (Jun 2025–Present)
**Tagline:** "Frontends for 150M+ people. Full-stack range, AI conviction, and a squad that ships."
**Email:** animeshsbasak@gmail.com
**Portfolio:** animeshbasak.com
**LinkedIn:** linkedin.com/in/animeshbasak
**GitHub:** github.com/animeshbasak
**X/Twitter:** @animeshsbasak
**Instagram:** insanemesh.ai
**WhatsApp:** +91 99713 40719
**Location:** New Delhi, India
**Stack:** React · React 19 · TypeScript · Next.js (16 on new builds) · React Native · Node.js · Spring Boot · Angular · Redux · Supabase · Vercel · Framer Motion · Zustand · Vitest · Sentry · Python · MCP
**AI Stack:** Claude/Anthropic API · Gemini API · Groq · OpenAI API · Ollama · Apify · LangChain · MCP
**Career:** Infosys → Sparklin → Paytm → MakeMyTrip → Airtel (7+ years)
**Job hunt target:** Staff Frontend Engineer · Principal Engineer · Engineering Manager
**Target companies:** Razorpay · Groww · BrowserStack · CRED · PhonePe · Meesho
**Content series:** #30NightsOfAI (LinkedIn + Instagram) — currently ~11 dispatches spanning career, products, AI/LLM, and engineering

### Career History (verified content — use exact values)

| Company | Title | Period | Key Metrics |
|---|---|---|---|
| Airtel Digital | Lead Engineer – Full Stack | Jun 2025–Present | ~150M MAU · leads 5–7 eng squad · owns MWeb + DWeb architecture · HLD/LLD · GrowthBook rollouts |
| MakeMyTrip | Senior Software Engineer II | Jul 2024–May 2025 | ~5M+ monthly sessions · Lighthouse 6→8-9 · 1000+ Sentry errors fixed in 48hrs · Rush Deals, Devotees |
| Paytm | Software Engineer | Oct 2021–Jun 2024 | ~3M active merchants · +40% EDC sales · 10-15% merchant engagement lift · Analytics SPOC |
| Sparklin | Frontend Developer | Jan 2021–Oct 2021 | ICICI Nirvana / internet banking components (Angular) |
| Infosys | Systems Engineer | Dec 2018–Jan 2021 | ANZ Bank FINACLE ecosystem · ReactJS · REST API automation |

---

## WHY THIS SKILL EXISTS

The most expensive mistake in vibe-coding is writing a build prompt before:

1. The product/feature scope is fully agreed
2. The visual direction is approved (not assumed)
3. The technical constraints are surfaced
4. The content is locked (real data, not placeholders)
5. The "do not touch" zones are explicitly stated

This skill enforces a structured pre-flight checklist before any build prompt is written.

---

## ⚠️ WHAT CHANGED (July 2026 re-sync — read this)

The previous version of this skill described **two separate apps** (insaneResumake +
Lakshya) linked by cross-app bridges over a shared Supabase project. **That is no longer
true.** As of the July 2026 live sync:

- **insaneResumake merged into Lakshya.** `insaneresumake.vercel.app` now 307-redirects to
  `lakshyaresumake.vercel.app`. The resume builder is a **surface inside Lakshya**, not a
  standalone product.
- **Lakshya is one unified app** — "Lakshya Hub" — at **getlakshya.animeshbasak.com**.
  Three connected surfaces + a discovery engine, one source of truth. No cross-app
  `window.open` bridges anymore.
- **Discovery is now 7 sources** (was LinkedIn + Naukri only).
- **Stack moved to Next.js 16 / React 19 / Supabase SSR / Groq added.**

Internal details carried over from the old build (exact Supabase columns, fit-score
weights, Apify actor IDs) are marked **"reconfirm before use"** below — they were not
re-verifiable from the public sites and may have drifted.

---

## THE FLAGSHIP — LAKSHYA (unified)

Lakshya is **one app**: "The operating system for running your job search like a project."
Three connected surfaces + a discovery engine, all backed by a single Supabase graph —
"No spreadsheet. No copy-paste."

```
┌───────────────────────────────────────────────────────────────────────┐
│                        LAKSHYA (one app, one graph)                    │
│                     getlakshya.animeshbasak.com · v0.9 · MIT           │
│                                                                        │
│  ┌──────────────┐   ┌──────────────┐   ┌────────────────────────────┐  │
│  │   RESUME     │   │    MATCH /    │   │           BOARD            │  │
│  │ parse+build  │→ │   EVALUATE    │→ │  Kanban: Applied →         │  │
│  │ PDF/DOCX     │   │ fit score ·   │   │  Interviewing → Offer      │  │
│  │ layout-aware │   │ skill gaps ·  │   │                            │  │
│  │              │   │ legitimacy    │   │                            │  │
│  └──────────────┘   └──────────────┘   └────────────────────────────┘  │
│         ▲                  ▲                        ▲                   │
│         └──────────────────┴────────────────────────┘                  │
│                            │                                           │
│                 ┌────────────────────────┐                            │
│                 │  JOB DISCOVERY ENGINE  │  ← 7 sources               │
│                 └────────────────────────┘                            │
│                            │                                           │
│                   ┌────────────────┐                                  │
│                   │    Supabase    │  single source of truth          │
│                   │   (SSR auth)   │                                  │
│                   └────────────────┘                                  │
└───────────────────────────────────────────────────────────────────────┘
```

### The Core User Loop

```
Discover jobs (7-source engine)
  → Evaluate a JD (fit score · skill gaps · legitimacy)
    → Build / tailor resume against it (Resume surface, layout-aware parse)
      → Apply, tracked on the Board (Kanban)
        → Move through Applied → Interviewing → Offer
```

### Surfaces — LOCKED (live-confirmed)

| Surface | What it does |
|---|---|
| **Resume** | PDF/DOCX upload, layout-aware parser + builder combined |
| **Match / Evaluate** | JD analyzer → fit score, skill gaps, legitimacy assessment |
| **Board** | Kanban application tracker (Applied → Interviewing → Offer) |
| **Job Discovery Engine** | Integrated 7-source search |

### Stack — LOCKED (live-confirmed)

Next.js 16 · React 19 · TypeScript · Supabase SSR · Anthropic · Gemini · Groq · @react-pdf · Zustand · Vanilla CSS + CSS Modules · Vercel · v0.9 · MIT license

---

## LAKSHYA SUPABASE SCHEMA — reconfirm before use

> ⚠️ Carried from the prior (two-app) build. Still one Supabase project, but column names
> and the `source` enum were **not** re-verifiable from the public site — treat as a
> starting draft, confirm against the live DB before relying on it in a build prompt.

Single Supabase project, SSR auth. Magic-link (single user today: animeshsbasak@gmail.com),
multi-user ready via `user_id` FK on all tables.

### resume_profiles

```sql
id                uuid PK (= auth.users.id)
target_titles     text[]          -- ['Staff Frontend Engineer', 'Lead Engineer']
skills            text[]          -- ['React', 'TypeScript', 'Next.js', ...]
target_locations  text[]          -- ['Delhi NCR', 'Remote India']
full_resume_text  text            -- raw text for AI operations
min_salary_lpa    integer
max_salary_lpa    integer
encrypted_api_key text            -- BYOK key, AES-256 encrypted, opt-in only
source            text            -- 'lakshya' | 'pdf' | 'manual'
synced_at         timestamptz
updated_at        timestamptz
```

### scrape_sessions

```sql
id              uuid PK
user_id         uuid FK → auth.users
source          text            -- one of the 7 discovery sources
query           text
status          text            -- 'running' | 'completed' | 'failed'
jobs_found      integer
jobs_saved      integer
error_message   text
created_at      timestamptz
completed_at    timestamptz
```

### jobs

```sql
id            uuid PK
user_id       uuid FK → auth.users
session_id    uuid FK → scrape_sessions
source        text            -- one of the 7 discovery sources
title         text
company       text
location      text
description   text            -- full JD text
url           text
salary_range  text            -- nullable
fit_score     integer         -- 0-100, computed on insert
dedup_hash    text UNIQUE     -- SHA256(lower(title) + lower(company))
scraped_at    timestamptz
```

### applications

```sql
id              uuid PK
user_id         uuid FK → auth.users
job_id          uuid FK → jobs
status          text     -- 'applied'|'interviewing'|'offer'  (Board columns)
applied_at      timestamptz
notes           text
resume_version  text
updated_at      timestamptz  -- follow-up nudge basis
```

### FIT SCORE ENGINE — reconfirm before use

```
⚠ Prior-build weights (not live-verified). Pure TS, no API cost, runs on job insert:
fitScore = titleMatch(40) + skillsOverlap(35) + locationMatch(25)
titleMatch:    exact=40 | partial=25 | none=0
skillsOverlap: (matchedSkills / totalUserSkills) × 35
locationMatch: remote=25 | targetCity=25 | otherCity=0
Thresholds: 80-100 Excellent · 60-79 Good · 40-59 Fair · 0-39 Weak
```

### DISCOVERY — reconfirm sources

Now **7 sources** (was LinkedIn + Naukri). Exact source list + actor IDs not live-verifiable —
confirm before writing a scraping build prompt. Prior method: Apify REST via Next.js server
actions (not MCP), poll every 3s, dedup on `dedup_hash`.

---

## ANIMESH'S ACTIVE PROJECTS — COMPLETE STATE (July 2026)

---

### PROJECT 1: Lakshya — flagship

**Type:** Unified job-hunt OS (resume + evaluate + board + discovery)
**Status:** ● LIVE — v0.9
**URL:** getlakshya.animeshbasak.com  (resume surface alias: lakshyaresumake.vercel.app)
**Repo:** Standalone repo
**Stack:** Next.js 16 · React 19 · TypeScript · Supabase SSR · Anthropic · Gemini · Groq · @react-pdf · Zustand · Vanilla CSS + Modules · Vercel · MIT
**Portfolio blurb:** "AI job-hunt copilot: resume → ATS fit score → 7-source discovery"

#### STRATEGIC DIRECTION

- One product, one graph — resume, evaluation, discovery, and tracking are surfaces of the same app, not separate tools.
- Deep quality over feature count.

#### AUTH

Supabase SSR, magic link. Single user today; multi-user ready. Resume data lives in the
same graph — no cross-app sync needed anymore (that was the old two-app model).

#### DESIGN SYSTEM — reconfirm tokens

> ⚠ Prior `--lk-*` tokens (not re-verified against current build):

```css
--lk-bg: #000000; --lk-surface: #0a0a0a; --lk-surface-2: #111111;
--lk-border: rgba(255,255,255,0.08); --lk-text: #ffffff; --lk-text-dim: rgba(255,255,255,0.5);
--lk-indigo: #6366f1;  /* primary */   --lk-cyan: #22d3ee;  /* active */
--lk-green: #22c55e;   /* offer */      --lk-yellow: #eab308; /* nudge */
--lk-red: #ef4444;     /* rejected */   --lk-dim: #555555;    /* muted */
--lk-radius: 6px;
```

Fonts: Geist Sans (UI) + Geist Mono (numbers, dates, IDs, scores) via next/font.

---

### PROJECT 2: PAARTH Agent

**Type:** LLM-agnostic personal agent with safety gating
**Status:** ◐ IN DEV
**Repo:** github.com/animeshbasak/Paarth
**Stack:** Python · MCP · Anthropic / Groq / Ollama (LLM-agnostic)
**What it is:** Standalone personal agent runtime — routes tasks, gates destructive actions,
runs across cloud + local models. Evolution of the PAARTH routing brain into its own agent.

---

### PROJECT 3: insanemesh.ai (PAARTH routing brain)

**Type:** Open-source routing brain for Claude Code (this repo)
**Status:** ● ACTIVE — V4
**Repo:** github.com/animeshbasak/Paarth
**Stack:** Claude Code · skill routing · cross-session memory
**What it is:** 53-skill routing brain with cross-session memory — auto-routes every task to
the right skill chain. Branded insanemesh.ai. This is the project this skill lives in.

---

### PROJECT 4: Portfolio — SYSTEM

**Type:** Personal portfolio site
**Status:** ● LIVE
**URL:** animeshbasak.com
**Repo:** Existing portfolio repo
**Stack:** Next.js 15 App Router · TypeScript · Vanilla CSS + CSS Modules · Framer Motion ONLY · Vercel
**Fonts:** Geist Sans + Geist Mono (next/font — no CDN)
**Design codename:** SYSTEM — Linear/Vercel/Raycast aesthetic

#### DESIGN TOKENS

```css
--pf-bg: #000000; --pf-surface: #0a0a0a; --pf-surface-2: #111111;
--pf-border: rgba(255,255,255,0.08); --pf-text: #ffffff; --pf-text-dim: rgba(255,255,255,0.5);
--pf-indigo: #6366f1; --pf-radius: 6px;
```

#### ANIMATION RULE — ABSOLUTE

Framer Motion ONLY. Never GSAP. Never Lenis. These cause scroll conflicts (proven in a prior V2 failure).

#### WORK section shows (live)

Lakshya Hub (● LIVE) · PAARTH Agent (◐ In Dev) · insanemesh.ai (● V4).
Contact surface: email · LinkedIn · GitHub · X · Instagram · WhatsApp.

---

### BACKLOG — not on current public portfolio (status unverified)

> These were on the roadmap in the prior build but do **not** appear on the current
> animeshbasak.com. Kept for reference; confirm with Animesh whether still active before
> treating as real.

- **DRISHTI** — prediction-market intelligence (India: cricket · elections · regional). Planned stack: Next.js · Three.js · Zustand · Supabase. Own brand (Drishti Blue/Purple).
- **cravingTrust** — hyperlocal street-food discovery ("IMDb for street food stalls"). Concept only.
- **insaneFit** — AI Indian fitness + nutrition tracker (React Native). Design stage.

---

## PROJECT STATUS QUICK REFERENCE

| Project | Status | URL / Repo | Next Action |
|---|---|---|---|
| Lakshya | ● LIVE v0.9 | getlakshya.animeshbasak.com | Iterate surfaces; confirm current sprint with Animesh |
| PAARTH Agent | ◐ IN DEV | github.com/animeshbasak/Paarth | Build out agent runtime |
| insanemesh.ai | ● ACTIVE V4 | github.com/animeshbasak/Paarth | Routing brain maintenance |
| Portfolio SYSTEM | ● LIVE | animeshbasak.com | Ongoing polish |
| DRISHTI | ◯ backlog (unverified) | TBD | Confirm if still active |
| cravingTrust | ◯ concept (unverified) | TBD | Confirm if still active |
| insaneFit | ◯ design (unverified) | TBD | Confirm if still active |

---

## PHASE 1 — UNDERSTAND THE REQUEST

Before responding, Claude must answer these internally:

- [ ] Which project does this relate to? (check project list above)
- [ ] Is this a new project or a feature addition to existing?
- [ ] Is the codebase healthy or are there known issues?
- [ ] Are there DO NOT TOUCH zones?
- [ ] Does this need auth / DB / third-party APIs?
- [ ] Is all content locked (real data — no placeholders)?
- [ ] Has visual direction been approved for this feature?

---

## PHASE 2 — DECISION POINTS

### Extract vs Fresh Framework

```
FRESH REPO if ANY are true:
  ✓ Core feature is broken
  ✓ Full retheme required
  ✓ Tight coupling makes extraction risky
  ✓ Less than 30% of code survives unchanged

EXTRACT if ALL are true:
  ✓ Code is working and stable
  ✓ Extraction touches < 20% of codebase
  ✓ Shared dependencies are minimal
  ✓ Design tokens already aligned
```

### Visual Direction (MANDATORY before any prompt)

**Rule: No build prompt is written until user has approved a visual reference.**

Tools in order:

1. **v0.dev** — component UI, instant, free (always start here)
2. **Framer** (framer.com) — full page / flow, free tier
3. **Penpot** (penpot.app) — design system / grids, fully free
4. **Bolt.new** — disposable full prototype
5. **Screenshot / reference site** — if user provides one

---

## PHASE 3 — PRE-BUILD CHECKLIST

```
ARCHITECTURE
[ ] New repo OR existing — decided
[ ] Supabase — new project OR shared project — decided
[ ] Deployment URL — decided
[ ] DO NOT TOUCH zones — listed

VISUAL
[ ] Design reference approved (v0.dev / Framer / screenshot)
[ ] Design tokens agreed
[ ] Mobile layout agreed
[ ] Animation library agreed

CONTENT
[ ] All copy finalised — no TBD
[ ] All metrics verified — no fabrication
[ ] All assets ready (correct paths)

TECHNICAL
[ ] Framework confirmed
[ ] Styling approach confirmed
[ ] Auth approach confirmed
[ ] DB schema drafted
[ ] Third-party API actor IDs known
[ ] Env vars listed

SCOPE
[ ] Sprint 1 scope agreed
[ ] Explicit exclusions listed
[ ] Done criteria defined
```

---

## PHASE 4 — HLD + LLD (MANDATORY — NO EXCEPTIONS)

**Rule: No build prompt is written until both HLD and LLD documents exist and are reviewed.**
This mirrors Animesh's professional workflow at Airtel Digital (HLD/LLD with architect sign-off).
Every project and every sprint — new or surgical — gets both documents before a single line of code.

### Where the files live

```
<repo-root>/
└── architecture/
    ├── HLD.md    ← High Level Design
    └── LLD.md    ← Low Level Design
```

For new repos (greenfield): create the `architecture/` folder as part of repo scaffolding.
For existing repos (surgical): add `architecture/` at root if not already present.
Both files are committed to the repo — they are living documentation, not throwaway artifacts.

---

### HLD.md — Template (always this structure)

```markdown
# [Project Name] — High Level Design

**Sprint / Version:** [e.g. Lakshya v0.9 · Sprint N]
**Author:** Animesh Basak
**Date:** [date]
**Status:** Draft → Review → Approved

---

## 1. Purpose
One paragraph. What problem does this project/sprint solve? Who is it for?

## 2. System Overview
High-level diagram showing the major components and how they connect.
Use ASCII art or Mermaid diagram. Every external dependency shown.

## 3. Key Design Decisions
Table of every major architectural choice made and why.

| Decision | Choice | Why | Trade-off |
|---|---|---|---|
| Styling | Vanilla CSS + Modules | No build dependency, full control | Verbose |
| Auth | Supabase SSR magic link | Passwordless | Email delay |
| Discovery | Apify REST (not MCP) | More reliable in server actions | Manual polling |

## 4. Data Flow
Step-by-step narrative of how data moves through the system for the primary use case.

## 5. External Dependencies
| Service | Purpose | Fallback if down |
|---|---|---|
| Supabase | Auth + DB | Show "service unavailable" |
| Apify | Job discovery | Retry with backoff, surface error |
| Claude / Gemini / Groq | Resume/JD AI | Manual entry fallback |
| Vercel | Hosting | N/A |

## 6. Security Considerations
- Auth: who can access what (RLS policies)
- Sensitive data: where it's stored, how it's protected
- BYOK: encryption approach

## 7. Scalability Notes
Current: single user. Multi-user: what changes (RLS already ready).

## 8. Out of Scope (this sprint)
Explicit list of what is NOT being built. Prevents scope creep.
```

---

### LLD.md — Template (always this structure)

```markdown
# [Project Name] — Low Level Design

**Sprint / Version:** [...]
**Author:** Animesh Basak
**Date:** [date]
**Status:** Draft → Review → Approved

---

## 1. File Structure
Complete file tree with one-line purpose per file.

## 2. Database Schema
Every table. Every column with type + constraint + purpose. Every index. Every RLS policy.

## 3. API / Server Actions
For each: name + path, input params (types), output shape, error cases, tables touched.

## 4. Component Breakdown
For each: name + path, props interface (TS), state, data fetching, callbacks, mobile behaviour.

## 5. State Management
What lives in: component state / URL params / Supabase / localStorage / Zustand.

## 6. Critical Algorithms
Pseudocode/TS for non-trivial logic: fit score, dedup hash, debounce autosave, BYOK enc/dec.

## 7. Environment Variables
Complete list. Public (NEXT_PUBLIC_) vs server-only. Required vs optional.

## 8. Error Handling Map
| Scenario | Error | User sees | Logged |
|---|---|---|---|

## 9. Done Criteria
Exact checklist. A sprint is not done until every item is ticked.
```

---

### HLD/LLD for Greenfield vs Surgical

**Greenfield (new repo):** HLD covers whole product; LLD covers Sprint 1 (append later sprints).
Both created before the panel prompt. Location: `architecture/` in new repo root.

**Surgical (existing repo, Claude Code):** HLD update = new section for this sprint (don't
overwrite). LLD = append cumulative sprint section. Both updated before the session starts.
Tell Claude Code: "Read architecture/HLD.md and architecture/LLD.md before making changes."

---

### Claude's Behaviour for HLD/LLD

1. Generate HLD first → present → "Review the HLD. Approve or request changes." → iterate.
2. Generate LLD → present → "Review the LLD. Approve or request changes." → iterate.
3. ONLY THEN → proceed to Phase 5 (build prompt).

Never skip this gate. Not even for "small" sprints. A surgical 3-file fix still gets a mini HLD/LLD.

---

## PHASE 5 — BUILD BRIEF OUTPUT

Only after Phase 4 (HLD + LLD) reviewed and approved, produce in this order:

1. **HLD.md** → `architecture/HLD.md`
2. **LLD.md** → `architecture/LLD.md`
3. **Visual references** (v0.dev / Framer — if not already approved)
4. **Build prompt** (Antigravity panel / Claude Code)

### Build Prompt Structure (always this exact order)

```
0.  ARCHITECTURE REF      — "Read architecture/HLD.md and LLD.md before starting"
1.  PROJECT CONTEXT       — what, who, repo, DO NOT TOUCH, deploy URL
2.  DESIGN SYSTEM         — all CSS tokens (exact), fonts with import, animation constraints
3.  TECH STACK            — framework, language, styling, auth, DB, APIs
4.  ENV VARS              — complete list needed
5.  DATABASE SCHEMA       — all tables, columns, types, constraints, RLS
6.  FILE STRUCTURE        — every path with one-line purpose
7.  PAGE BY PAGE SPEC     — exact content, exact behaviour, exact copy, exact interactions
8.  CONTENT LOCK          — all verified copy, metrics, names, URLs
9.  DO NOT TOUCH          — explicit file/route list
10. DONE CRITERIA         — checklist format, exact definition of complete
```

---

## ANTI-PATTERNS — NEVER DO THESE

- ❌ Write build prompt before HLD is reviewed and approved
- ❌ Write build prompt before LLD is reviewed and approved
- ❌ Skip HLD/LLD for "small" sprints — every sprint gets both, always
- ❌ Write HLD/LLD without saving to architecture/ folder in repo
- ❌ Write build prompt before visual direction approved
- ❌ Use placeholder content ("add your bio here", "insert metric")
- ❌ Leave architecture decisions open-ended
- ❌ Omit DO NOT TOUCH zones from prompt
- ❌ Assume library compatibility — always check known conflicts
- ❌ Fabricate metrics, company names, job titles, dates
- ❌ Vague animation specs ("add some animations")
- ❌ GSAP + Lenis together — known scroll conflict (proven in Portfolio V2 failure)
- ❌ Tailwind in Animesh's projects — Vanilla CSS + CSS Modules only
- ❌ Treat Lakshya as two apps — it's ONE unified app now (resume is a surface, not a separate product)
- ❌ Reference insaneResumake as a live standalone product — it merged into Lakshya
- ❌ Rely on the "reconfirm before use" internals (schema columns, fit weights, actor IDs) without checking the live DB/repo first

---

## ANIMESH'S STANDING DEFAULTS

| Decision | Default |
|---|---|
| Framework | Next.js 16 (new builds) / 15 (portfolio), App Router |
| Language | TypeScript — strict mode, no any |
| Styling | Vanilla CSS + CSS Modules — NO Tailwind |
| Animations | Framer Motion ONLY — never GSAP |
| State | Local state + Supabase as source of truth; Zustand where a store is needed |
| Auth | Supabase SSR magic link |
| Database | Supabase (single project for Lakshya) |
| Deployment | Vercel |
| Fonts | Geist Sans + Geist Mono — next/font only (no CDN) |
| Design language | SYSTEM — #000000 · #6366f1 indigo · 6px radius |
| AI providers | Anthropic + Gemini + Groq (Lakshya) · Anthropic/Groq/Ollama (PAARTH Agent) |
| Content rule | NEVER fabricate — all metrics from resume/portfolio only |
| Architecture docs | HLD.md + LLD.md in architecture/ folder — mandatory before every sprint |
| Visual approval | v0.dev first → Framer for flows → then write prompt |
| BYOK | Memory-only when anonymous · encrypted Supabase after login (opt-in) |
