# OmniRoute Spike — Lessons

**Status:** archived 2026-08-02. Code lives on branch `spike/omniroute-1a`
(tag `spike/omniroute-1a-snapshot`), never merged to `main`.
**Recon documents:** `architecture/archive/{HLD,LLD}-omniroute.md` + `PAARTH-OMNI-STATUS.md`.

## Why this was archived

PAARTH is the smart layer between a human and an LLM: router, skills, memory,
safety, cost. Phase 1A of the OmniRoute integration was a well-built 4,732-line
spike that made PAARTH something else — a **gateway operator**. It shipped a
process supervisor, a singleton lease, a session registry, a health/readiness
ladder, a provisioning system, and a managed launcher that had to replace `claude`
itself. Every one of those is competent work. None of them is PAARTH's job.

The spike's real output was never the code. It was **knowledge about what a router
has to get right**, most of it learned by verifying claims against installed
reality and finding the claims wrong. That knowledge is below. PAARTH should get
smarter from it, not become a gateway.

---

## 1. The gate method (the most transferable thing here)

Before writing implementation code, the spike enumerated eight load-bearing
assumptions (G1–G8) and **verified each against the installed source**, not
against documentation, memory, or the upstream README. Verdicts were recorded with
file paths and line numbers so a future reader can re-check them.

Result: of eight gates, **one failed outright (G5), two passed only via a mechanism
the spec never named (G2, G4), one passed but shipped insecure by default (G7), and
one was materially weaker than assumed (G8)**. A spec-driven implementation that
skipped this gate would have shipped four latent design defects.

The generalizable rule:

> Enumerate the assumptions your design is load-bearing on. Verify each against
> installed reality. Record the verdict with a file:line citation. Assumptions that
> survive become invariants; assumptions that die become design changes *before*
> code exists, not bug reports after.

Two supporting habits, both of which paid for themselves:

- **A prior recon note is a hypothesis, not a fact.** The 2026-07-30 recon recorded
  `g4f-ollama` as the local-Ollama provider. The 2026-08-01 source check found it is
  a rate-limited (5 req/min) *hosted third-party gateway*; the real local slug is
  `ollama-local`. Trusting the earlier note would have silently broken the entire
  offline-floor guarantee the first time a stranger's free tier ran out. Superseding
  a memory entry is a normal outcome, and superseded entries must say so explicitly.
- **Documentation lies about its own code.** `SECURITY.md` claimed `enforceSecrets()`
  makes the server refuse to start without secrets. That enforcement path is dead
  code by the codebase's own comments; the real boot path silently auto-generates.
  Never assert documented fail-fast behavior in a diagnostic — assert the observable
  state instead.

---

## 2. Findings worth keeping

### 2.1 Alias indirection, and the no-CAS residual

The obvious mechanism (`setActiveCombo()`) was dead code — zero call sites. The
obvious alternative (rewriting combo contents in place) was a read-merge-write over
an array with no version column: a genuine TOCTOU race.

The mechanism that actually worked was **a level of indirection**: a
`model_combo_mappings` row whose `pattern` is a literal alias (`paarth-active`) and
whose `combo_id` is a single scalar FK. Repointing is one
`UPDATE ... SET combo_id=? WHERE id=?` — last-writer-wins on one column, not a
merge over a collection.

> **Lesson:** when you need to atomically swap *which thing is active*, add a
> pointer row and swap the pointer. Never rewrite the thing itself. A one-column
> update is atomic enough without CAS; a read-merge-write is not, ever.

**Residual gap, honestly recorded:** there is still no DB-level CAS on that update.
The mitigation was **single-writer discipline** — every PAARTH-side write funnels
through one function behind one `config.lock`. That closes the race for all writes
PAARTH makes, and leaves exactly one unmitigated case: a human editing the mapping
through the vendor's own admin UI concurrently. The correct response to an
unmitigable race is not to pretend it's closed — it is to **add a drift check to
the diagnostic path** (verify the mapping still points where we think, on every
doctor run) so the race is *detected* even when it can't be *prevented*.

### 2.2 Replay honesty — the boundary is the first byte

Transparent retry is safe **only before any response bytes or tool-use blocks have
reached the client**. After that, a retry either duplicates a tool call or rewrites
history the user already saw.

The upstream gateway got this right in a way worth copying: two *independently
gated* flags. `STREAM_RECOVERY_ENABLED` holds the opening SSE window for 750 ms — a
genuine pre-commit boundary — and retries invisibly only inside it. A separate,
default-off `STREAM_RECOVERY_MIDSTREAM_ENABLED` is the only path to post-commit
retry. The spike enabled the first and force-disabled the second.

> **Lesson:** a retry policy needs a *commit point*, and pre-commit and post-commit
> retry must be separate switches. One "enable retries" flag spanning both is a
> correctness bug wearing a feature's clothes.

The user-facing guarantee this buys is worth stating in exactly this shape:

> Retryable failures detected before streaming begins are handled transparently.
> Once any bytes or tool-use blocks have reached the client, a failure surfaces as a
> visible failed turn and is never silently replayed. Nothing fails silently.

### 2.3 Ships-insecure-by-default → force overrides, then assert them every run

Every security requirement was *achievable*, and every default pointed the wrong way:

| Requirement | Vendor default | Override |
|---|---|---|
| Loopback bind | `HOST` = `0.0.0.0` | force `127.0.0.1` |
| Required API auth | `REQUIRE_API_KEY` = `false` | force `true` |
| Real dashboard secret | `INITIAL_PASSWORD` = literal `CHANGEME` | generate random at install |
| Response/semantic cache | `semanticCacheEnabled` = `true` | force `false` |
| Cloud sync / tunnel | `cloudEnabled` true but inert | leave `CLOUD_URL` unset |
| CORS | fail-closed | assert `CORS_ALLOW_ALL` never set |

Two instance-boundary facts found only by actually running it: a shared `DATA_DIR`
means a second instance on a different port still shares the *same database,
dashboard password, provider connections, and keys*; and the CLI loads fallback
`.env` files from the user's home, the caller's cwd, **and** the package root. Both
require a dedicated data directory plus a private runtime `HOME`/cwd to close.

> **Lesson:** forcing a secure override is half the job. The other half is asserting
> it on **every** diagnostic run, because a vendor upgrade or a human editing the
> config directly can silently revert it.

**And the sharpest lesson, learned during this teardown rather than during the
build:** the archived config declared `HOST=127.0.0.1`, but the gateway process
found still running on 2026-08-02 was bound to `*:20128` — reachable from the LAN.
The process had started at 16:45; the config was written at 17:35. The override was
correct and simply **never applied to the already-running process**.

> **Forced overrides bind at launch, not at config-write.** A config file is
> evidence about the *next* process, never about the running one. Any check that
> reads config to describe live state is reporting a wish. Probe the process.

(Auth was enforced — the LAN probe returned 401 — so this was an exposed login
surface, not an open API. The distinction is worth being precise about, and it does
not make the finding less real.)

### 2.4 Capability is derived, never a flag

There was no single "is this model usable by this client" field. Usability had to be
derived from three independent signals: the provider's `format`, `toolCalling`
resolved through a fallback cascade, and stream resolution — which has *no static
flag at all* because it is decided per request.

> **Lesson:** when a capability question has no single authoritative field, write an
> explicit named derivation function and test it as a unit. Do not scatter the
> heuristic across call sites, and do not pick the one field that looks closest and
> hope. Re-verify the derivation on every vendor version bump — the constant sets it
> depends on are hardcoded, not queryable, so they drift silently.

### 2.5 Honest degradation beats a plausible number

Two capabilities were simply unavailable, and both were handled by saying so:

- **Per-session usage attribution (G5, failed).** The gateway reads `X-Session-Id`
  for routing, but usage telemetry keys off a *deliberately different* header
  (`X-OmniRoute-Session-Id`) persisted to `call_logs.session_tag` — and no usage
  route exposes that as a filter, regardless of which header you send. So the
  statusline shows `last global:`, never a fabricated per-session figure.
- **Per-day-per-combo spend (G8).** No usage route accepts a timezone parameter;
  all bucketing is raw `DATE(timestamp)`. No single route joins both a specific
  combo and a specific day. A number here would require client-side joins across
  two differently-bucketed sources and would be an estimate presented as measurement.
  So `spend` reports `unavailable` **with the reason attached**.

> **Lesson — the honesty discipline, generalized:** every figure a tool prints
> carries its provenance — **measured** (observed here), **estimated** (derived, with
> the method named), or **unavailable** (with the reason). Unknown must never render
> as `0`, because `0` is a measurement and a wrong one. *This is the one keep-item
> from the spike that landed in PAARTH proper: see `bin/paarth-cost`.*

### 2.6 Version pinning has to cover the runtime, not just the package

Pinning `omniroute@3.8.49` was necessary and not sufficient. The vendor's engine
range rejects Node 20, but the CLI can pass its own check and then spawn its server
under a *different* `node` binary found on `PATH`. The fix was recording the verified
interpreter path and prepending that exact runtime to the child's `PATH`.

The teardown confirmed the risk was real: the process still running had been
launched under `node v20.20.1` — outside the supported range the docs demand.

> **Lesson:** pin the package *and* the interpreter, and pin it for spawned children,
> not just the parent process.

---

## 3. Lifecycle patterns worth stealing

These solved real, reproducible bugs (the spike's own test suite reached 33/33 only
after each was in place). They are process-lifecycle patterns, not gateway concepts —
reusable anywhere PAARTH manages a long-lived local process.

**Identity = pid + process-start-time + boot_id.** A bare pid is not an identity; pids
are reused. `omni_is_stale()` compares the recorded start-time against the live one
(Linux: field 22 of `/proc/<pid>/stat`, split from the *last* `)` because the comm
field can contain parens; macOS: `ps -o lstart=`), with `boot_id` as defense in
depth. Reaping on pid-liveness alone eventually kills an innocent process.

**Publish the lock, then the identity, then a `.complete` sentinel.** The original
lease used `mkdir` (correctly atomic) and then wrote identity *inside* the lock. A
second contender that arrived in between read an empty start-time, judged the lease
stale, and stole it. The atomic primitive was never the bug — the **response logic
after acquiring it** was. Fix: a `.complete` marker written last; a lease without it
is treated as in-progress, not stale.

> **Lesson:** an atomic lock only makes the *acquisition* atomic. If readers can
> observe a half-initialized lock, you have a race regardless. Publish a completion
> sentinel and make readers require it.

**Bounded, process-bound intent markers.** A `shutdown.marker` blocks autonomous
restarts. To let an explicit `up` proceed without deleting it prematurely, the
startup intent records pid + start-time + boot_id + a 120-second TTL. A crashed `up`
therefore never leaves a durable bypass. Optional signals (`boot_id` can be denied
on sandboxed macOS) must weaken the check, never make the operation impossible.

**Tri-state liveness: live / stale / indeterminate.** The SessionStart hook returns
`None` when it cannot tell (bash missing, timeout, lib unavailable) and surfaces
*no notice at all* in that case. An indeterminate check must never produce a
confident claim in either direction.

**Compact at the choke point.** `events.jsonl` was not valid JSONL — a pretty-printing
writer emitted multi-line JSON, so every consumer's line-oriented parse was wrong.
Fixing the readers would have been endless; the fix was one `jq -c` at the single
write function. Concurrent-append corruption then became reproducible and fixable
rather than intermittent.

> **Lesson:** enforce a format invariant at the one place that writes it, never at
> the N places that read it.

---

## 4. Lessons from the teardown itself

- **An uncommitted spike is an unarchivable spike.** 4,732 lines across 13 files
  existed only in a working tree. Nothing could be branched, tagged, diffed against,
  or reverted "to the pre-spike tag" — because there was no tag, and no commit. Branch
  and commit an exploratory spike *on day one*; a spike branch costs nothing and is
  the only thing that makes the work reversible.
- **Stale lifecycle state is the normal end state, not the exception.** At teardown:
  `shutdown.marker` present while the gateway served traffic; `supervisor.lock/pid`
  pointing at a dead pid; `gateway.pid` pointing at a different dead pid; the live
  listener matching none of them. Every one of these is exactly the case the
  GC-identity design was built for — which is the strongest available evidence the
  design was correct.
- **Delete the instance, and you retire its secrets with it — but check what else
  lives in the same file.** The dashboard password was retired by removing the
  instance. The same SQLite file also held authenticated provider connections, so
  the state was archived to a `0600` tarball outside the repo before deletion rather
  than destroyed.

---

## 5. What a native PAARTH router should reuse vs reject

**Reuse:**

| Pattern | Why |
|---|---|
| Pointer-swap for "which target is active" | Atomic without CAS; the single best structural idea in the spike |
| Pre-commit-only transparent retry, separate switches | Correctness boundary, not a tuning knob |
| Derived capability + named derivation function | No vendor exposes one honest "is this usable" flag |
| measured / estimated / unavailable tagging | Already landed in `bin/paarth-cost` |
| pid + start-time + boot_id identity | Any managed local process |
| Publish-lock → identity → `.complete` | Cheap; prevents a race that is very hard to debug |
| Tri-state liveness with silent indeterminate | Prevents confident wrong claims |
| Format invariant enforced at the writer | One-line fix for a whole class of parse bugs |
| Gate-before-build with file:line citations | The method that found all of the above |

**Reject:**

| Thing | Why |
|---|---|
| Owning a gateway process | Supervisor, lease, restart caps, readiness ladder — none of it is router work |
| Replacing `claude` with a managed launcher | If the only supported entry point is your wrapper, you are the platform, not a layer under it |
| A session registry | PAARTH already has memory and routes; a second lifecycle store is duplicate state |
| Provisioning vendor config | Config drift becomes yours to detect and repair forever |
| Vendor-shaped alias/combo vocabulary | Routing concepts must be PAARTH's own, or they retire with the vendor |
| Per-provider credential custody | Holding other services' keys is an obligation, not a feature |

The dividing line, stated once: **PAARTH decides *what* should handle a task. It must
not own *the process that runs it*.** Everything in the reject column follows from
crossing that line, and every item in the reuse column survives without it.

---

## Attribution

[OmniRoute](https://github.com/diegosouzapw/omniroute) (diegosouzapw, MIT) was
studied as a reference implementation at version `3.8.49`. Findings above cite its
source by path and line as read at that version; they are observations about one
pinned version, not claims about the project's current state. No OmniRoute code was
vendored into PAARTH — the spike consumed it as an external runtime, and this
document is what remains.
