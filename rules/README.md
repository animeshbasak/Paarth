# Rules

Rules are *what* always holds. Skills are *how* to do a specific task. This
split mirrors ECC's rules/skills model, sized for paarth.

- **Skills** (`skills/*/SKILL.md`) are playbooks: loaded when a task matches,
  optional, many, task-shaped.
- **Rules** (`rules/**`) are standards: loaded every session, mandatory,
  few, session-shaped.

If a piece of prose describes "how to debug X" it's a skill. If it describes
"what must be true on every task regardless of X" it's a rule.

## `rules/core/`

Always-loaded discipline. Every file here applies to every task, every
model, every agent — no task-matching, no opt-out except where a rule
explicitly names one (e.g. `PAARTH_GATEGUARD=off`).

| File | Governs |
|---|---|
| `discipline.md` | Verify-before-done: reproduce, confirm, verify wide, evidence block |
| `safety.md` | Destructive/irreversible action policy |
| `honesty.md` | Calibration, labeling claims, disagreement |
| `memory.md` | Ground-truth hierarchy, when to recall/write |
| `prompt-defense.md` | Baseline defense block injected into every agent |

## Precedence

When a rule and a skill conflict, **the rule wins** — a skill can add
process on top of a rule but cannot loosen it. When two rules conflict,
`safety.md` wins (irreversibility trumps everything else).

## Format

Every rule file starts with frontmatter (`name`, `description`, `scope`)
so tooling (`paarth-compile`, `paarth-validate`) can parse and inject it
without parsing prose. `scope: always` means "load in every session for
every agent." Future scopes (`scope: <agent-name>`) may be added later —
none exist yet.

## Compile-time injection

`paarth-compile` reads `rules/core/*.md`, strips frontmatter, and injects
the bodies into each adapter's always-on file (CLAUDE.md, `.cursorrules`,
etc.) and — for `prompt-defense.md` specifically — into every agent
definition. Source files here stay clean; adapters are generated, never
hand-edited to add rule content.
