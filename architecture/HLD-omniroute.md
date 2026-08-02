# HLD — PAARTH × OmniRoute Integration (Phase 1A)

Status: **IMPLEMENTED — Phase 1A code, process isolation, and contract integration complete (2026-08-01); real-provider activation gate pending.**
Spec version implemented against: v2.3 (invariants I1–I20, gates G1–G8, §A–§F).
Target: PAARTH v4.1.0, Phase 1A (continuity) only. Phase 1B (budget automation) requires
a separate approval per the spec's own gating rule, and per this HLD's G2 finding is now
*technically* eligible (see below) but still deferred.

This document records the architecture gate completed before implementation. A prior
session (2026-07-30) began the recon and found six spec-vs-reality conflicts; the
2026-08-01 implementation then revalidated the load-bearing API and CLI assumptions
against the local OmniRoute source at
`../references/OmniRoute` (v3.8.49, confirmed via `package.json`) and current live
Claude Code docs. The resulting runtime lives under `adapters/omniroute/`,
`bin/paarth-{omni,code}`, and `skills/omni-route/`.

## 1. Paarth-side ground truth (unchanged since 2026-07-30 recon, re-confirmed today)

- **`paarth-switch` mode detection is file-presence-based, not enum-based.**
  `cmd_status()` (bin/paarth-switch:263–283) checks `[[ -f "$ENV_FILE" ]]` to decide
  `mode: local` vs `mode: anthropic` — there is no mode string stored anywhere. Omni
  mode must follow the same pattern: a dedicated sentinel file
  (`~/.paarth/omni/enabled`), checked before the existing `ENV_FILE` check, printing
  `mode:  omni` in the same two-space-padded format the brain's
  `awk '/^mode:/ {print $2}'` already parses correctly (multiple spaces don't affect
  awk's field split).
- **A budget brake already exists**: `bin/paarth-cost-alerts` reads
  `~/.paarth/cost/budget.json` (`daily_usd`, `alert_thresholds`, `auto_downgrade`)
  and idempotently drops/clears `~/.paarth/auto-downgrade.flag` on threshold
  crossings. Phase 1B must hook into this flag (or extend `budget.json`), not invent
  a second budget store.
- **`bin/paarth-doctor` is a 7-line wrapper** around `paarth-install-state doctor` —
  it is not where OmniRoute diagnostics belong. `paarth-omni doctor` is correctly the
  richer, independent diagnostic surface per the spec.
- **SessionStart (`hooks/paarth-session-start.py`) must stay network-free** — it runs
  on every session start; `ensure-ready` (which does an authenticated health call)
  can only run from `paarth-code` at launch, never from the hook.
- Test convention: `TMPHOME=$(mktemp -d)`, `HOME="$TMPHOME"`, inline heredoc stub
  binaries on `PATH`, idempotency asserted by running a binary twice and checking
  side effects don't double (see `test-cost-alerts.sh`).
- `skills/paarth/SKILL.md` backend-detection line
  (`backend=$(paarth-switch status | awk '/^mode:/ {print $2}')`) needs one new
  table row (tier B, mandatory `fable-parity`) — additive only, per I13/I18.

## 2. Architecture gates — verdicts (this session, against installed v3.8.49 source + live Claude Code docs)

### G1 — Replay honesty: **PASS**
`STREAM_RECOVERY_ENABLED` (docs/reference/ENVIRONMENT.md:897; constants in
`open-sse/config/constants.ts`: `STREAM_RECOVERY = {HOLDBACK_MS: 750,
BUFFER_MAX_BYTES: 65536, EARLY_RETRY_MAX: 4}`) holds the opening SSE window for
750ms — a genuine pre-commit boundary — and retries invisibly only within that
window. A **separate**, independently-gated, default-off flag
`STREAM_RECOVERY_MIDSTREAM_ENABLED` is required for any post-commit retry, and even
then only re-requests+stitches a prefill with zero tool calls in flight
(`src/sse/handlers/chat.ts:1505-1525`, requires "zero useful frames" sent).
**Decision:** enable `STREAM_RECOVERY_ENABLED` and force
`STREAM_RECOVERY_MIDSTREAM_ENABLED=false`. This satisfies invariant **I2 · Replay honesty** from the
approved v2.3 spec, whose public guarantee — reproduced here verbatim so it lives
in this repo rather than only in the original spec text — reads exactly:

> *While the gateway is healthy: retryable provider failures detected before
> response streaming begins are handled transparently through the ladder. Once any
> response bytes or tool-use blocks have reached Claude Code, a provider failure
> surfaces as a failed turn and is never silently replayed. If the gateway process
> dies, the singleton supervisor restores it on the same endpoint and running
> sessions resume on their next request; if restoration fails, sessions are
> degraded until relaunch. At launch, `paarth-code` walks the ladder. Nothing
> fails silently. The only unrecoverable state is no gateway + no internet + no
> local model.*

Invariant **I3 · One managed launcher** (also from the approved v2.3 spec) governs
`paarth-code`'s exclusivity as the omni-mode launcher (LLD §7): `paarth-switch env`
remains available for debugging but MUST print `UNMANAGED LAUNCH: no supervision,
no session registration, no fallback ladder, no budget enforcement.` when used in
omni mode — quickstart docs and this reference must never suggest `eval env` as an
omni-mode launch path.

### G2 — Alias + atomicity: **PASS** (via a mechanism the spec didn't name)
Initial research found `setActiveCombo()` (src/lib/db/combos.ts:356-360) is dead
code (zero call sites) and direct combo-content rewrite (`updateCombo()`,
src/lib/db/combos.ts:199-266) is a plain SELECT-then-UPDATE with no version/CAS —
a real TOCTOU race if combos were rewritten in place.

A follow-up pass found the actual mechanism: **`model_combo_mappings`**
(`src/app/api/model-combo-mappings/route.ts` + `[id]/route.ts`, table
`model_combo_mappings`, migration `010_model_combo_mappings.sql`: `pattern TEXT,
combo_id TEXT, priority INTEGER, enabled INTEGER`). Every inbound request resolves
its serving combo through this table: `resolveRoutingModel()` reads the client's
`model` field verbatim (`src/sse/handlers/resolveRoutingModel.ts:22`), then
`getComboForModel()` → `resolveComboForModel()` (src/lib/db/modelComboMappings.ts:216-249)
glob-matches `pattern` against it in priority order and returns the mapped combo.
A literal string like `paarth-active` (no glob metacharacters) works as an
exact-match pattern. Repointing which combo it maps to is
`updateModelComboMapping()` (modelComboMappings.ts:155-194) — a single
`UPDATE model_combo_mappings SET combo_id=? ... WHERE id=?`, one scalar FK column,
last-writer-wins — not the read-merge-write-over-an-array hazard that makes raw
combo-content edits risky. It persists in the same SQLite file as everything else
(`SQLITE_FILE`, src/lib/db/core.ts:91), so it survives gateway restart.

**Residual gap:** no DB-level version/CAS on the repoint UPDATE. **Mitigation:**
Paarth's own `config.lock` (I4) already serializes every write to this mapping
through one function — single-writer discipline from Paarth's side closes the gap
for all Paarth-driven writes. The only unmitigated risk is a human editing the
mapping directly through OmniRoute's own admin UI/API concurrently with Paarth —
out of scope for Phase 1A, flagged as a `doctor` check (verify the mapping's
`comboId` still matches Paarth's expected route-state on every `paarth-omni doctor`
run, not just at write time).

**Consequence:** I20's **G2-passed branch applies**. Managed omni sessions always
launch with `ANTHROPIC_MODEL=paarth-active`. `paarth-omni combo cheap|dev` is a live
repoint (`PUT /api/model-combo-mappings/{alias_mapping_id} {comboId: ...}`) — no
relaunch needed. **Phase 1B is no longer architecturally blocked** by G2 (it remains
gated by the spec's separate "1A live for one real working day" rule and its own
approval).

### G3 — Strategy representability: **PASS**, and richer than the spec assumed
Nested combos are natively supported: `validateComboDAG()` /
`resolveNestedComboModels()` (open-sse/services/combo/comboStructure.ts:339-411),
cycle detection, `MAX_COMBO_DEPTH = 3` (clampable to 10). The schema additionally
has a purpose-built `compositeTiers`/`fallbackTier` construct
(src/shared/validation/schemas/combo.ts) for exactly the "free-tier fallback nested
in a priority parent" pattern — better than manually nesting a `paarth-free` combo
inside `paarth-dev` by name-matching, though both work. A native
`"context-optimized"` strategy exists (`sortTargetsByContextSize`,
comboStructure.ts:413-425) plus an independent request-size compatibility filter
that excludes targets whose context window can't fit the estimated request
(comboStructure.ts:434-499). **Decision:** Phase 1A keeps `paarth-dev` /
`paarth-cheap` as two flat `priority`-strategy combos (simplicity over cleverness
for the first ship); the `compositeTiers` construct and context-fit strategy are
noted for Phase 2 exactly as the spec already scoped them (§C).

### G4 — Catalog + L0 readiness: **PASS, with an explicit derivation step required**
No unified "Claude-Code-compatible" flag exists. Capability membership must be
derived from three independent signals: (a) `format` field on `RegistryEntry`
(open-sse/config/providers/shared.ts:105, e.g. `format: "claude"` for the
`claude`/`anthropic` registry entries), (b) `toolCalling` resolved via a fallback
cascade (`getResolvedModelCapabilities`, src/lib/modelCapabilities.ts:521-609), (c)
streaming has no static flag at all — it's request-time (`forceStream`, resolved by
`resolveStreamFlag`). **Decision:** `ensure-ready.sh` implements a small derivation
function (format compatible AND toolCalling resolves true AND no
`forceStream:false` conflict) rather than trusting a single field — this becomes a
named, tested unit in the LLD, and must be re-verified on every OmniRoute version
bump per I9.

L0 (the Claude Code subscription/OAuth connection) exists functionally, just not
under that name: registry id `"claude"` (alias `"cc"`,
open-sse/config/providers/registry/claude/index.ts:14-29) has `authType: "oauth"`
with auto-refresh (`refreshClaudeOAuthToken`,
open-sse/services/tokenRefresh/providers/claudeOAuth.ts:11-65). On unrecoverable
refresh failure the connection's `testStatus` is set to `"invalid"` and
`comboPredicates.ts:355-379` automatically excludes any connection with
`testStatus` in `{invalid, expired, rate_limited, ...}` from combo eligibility —
this is a per-connection runtime field, not a static template flag, but it is
correctly wired: an auth failure does remove L0 from readiness without operator
intervention, satisfying I1's per-branch readiness gating.

### G5 — Session correlation: **FAILS as spec'd; degrades honestly per I15**
OmniRoute does read and preserve `X-Session-Id` for routing/session-affinity
(`extractExternalSessionId()`, open-sse/services/sessionManager.ts:332-346) — but
the header that actually reaches usage telemetry is a **different, deliberately
distinct** header, `X-OmniRoute-Session-Id` (note the "-Id" suffix), persisted to
`call_logs.session_tag` (open-sse/handlers/chatCore/attemptLogging.ts:60-63,278).
Worse: even though `getCallLogs()` supports a `sessionTag` filter internally
(src/lib/usage/callLogs.ts:823), its only caller — `GET /api/usage/call-logs` —
never exposes it as a query parameter. **There is currently no way to query
OmniRoute's usage data filtered by session**, regardless of which header is sent.
**Decision:** per gate-disposition table row (spec §B), this is an accepted,
designed-for failure mode — I11 still injects `PAARTH_SESSION_ID`/`PAARTH_BACKEND`
(fully functional, Paarth-internal), and additionally sends
`X-OmniRoute-Session-Id` via `ANTHROPIC_CUSTOM_HEADERS` so the data is at least
captured in `call_logs.session_tag` for possible future manual SQL analysis — but
the statusline honestly shows `last global:` (I15), never a fabricated per-session
figure.

### G6 — Hook powers + custom headers: **PASS, confirmed live**
Live-fetched from `code.claude.com/docs/en/hooks`: `{"continue": false}` is a
universal hook JSON field across all hook events including SessionStart —
"Claude stops processing entirely after the hook runs. Takes precedence over any
event-specific decision fields." Pair with `stopReason` for the user-facing
message. Live-fetched from `code.claude.com/docs/en/env-vars`:
`ANTHROPIC_CUSTOM_HEADERS` is a real, documented env var with
**newline-delimited `"Header-Name: value"` syntax** (not JSON) — settable via
`settings.json`'s `env` block. **Decision:** SessionStart hook uses `continue: false`
as its verified stop mechanism (no warn-only fallback needed); `paarth-code`
injects `ANTHROPIC_CUSTOM_HEADERS="X-Session-Id: <uuid>\nX-OmniRoute-Session-Id: <uuid>"`.

### G7 — Security posture: **PASS, but ships-insecure-by-default unless Paarth forces overrides**
Every I8 requirement is configurable, but defaults point the wrong way:

| Requirement | Default | Override needed |
|---|---|---|
| Loopback bind | `HOST`/`OMNIROUTE_SERVER_HOST` default `0.0.0.0` | force `127.0.0.1` in install/config |
| Required API auth | `REQUIRE_API_KEY=false` by default | force `true` |
| Generated (not default) secrets | `JWT_SECRET`/`API_KEY_SECRET` auto-generate silently if unset (fine) — but `INITIAL_PASSWORD=CHANGEME` ships as a literal placeholder, flagged insecure in-code but not blocked | install.sh must generate and set a real random `INITIAL_PASSWORD`, never leave `CHANGEME` |
| No cloud sync/tunnel | `cloudEnabled: true` setting, but inert without `CLOUD_URL` (blank by default) and the sync scheduler only runs from unused `server-init.ts` — effectively off | leave `CLOUD_URL` unset; don't set `NGROK_AUTHTOKEN`/`TAILSCALE_AUTHKEY` |
| Response/semantic cache off | `semanticCacheEnabled: true` by default (distinct field from `compressionMode`) | `PUT /api/settings/cache-config {semanticCacheEnabled: false}` |
| CORS restricted | fail-closed by default (`CORS_ALLOW_ALL` must be explicitly `true` to open) | no change needed — assert `CORS_ALLOW_ALL` is never set |
| No credential logging | real redaction layer exists (`logRedaction.ts`, pino hook, regex-scrubs bearer/api-key/etc, defense-in-depth on top of call-site maskers) | no change needed |
| File permissions | OmniRoute already sets 0600/0700 on its own OAuth/token files | Paarth's own `~/.paarth/omni/*` files need their own 0600/0700 independently |

The real activation uncovered two additional instance-boundary facts. First,
`DATA_DIR` must be dedicated per gateway; otherwise a second checkout on another
port still shares the same SQLite database, dashboard password, provider
connections, keys, and usage. Second, the v3.8.49 CLI loads fallback `.env` files
from the user's default OmniRoute home, the caller's working directory, and the
package root. Paarth closes both paths with a dedicated data directory and private
runtime `HOME`/cwd, plus OmniRoute's `OMNIROUTE_CLI_SKIP_REPO_ENV=1` switch. Its
embed and live WebSocket sidecars are also assigned distinct dedicated ports via
the documented `EMBED_WS_PROXY_PORT` and `LIVE_WS_PORT` variables.

One documentation/reality gap worth flagging even though it doesn't block us:
`SECURITY.md` claims `enforceSecrets()` makes the server "not start without them" —
that enforcement path (`server-init.ts`) is dead code per the codebase's own
comments; the real boot path silently auto-generates secrets instead. Functionally
fine for us, but doctor should not assert the documented fail-fast behavior since
it doesn't exist — only assert that generated secrets are present and non-default.

**Decision:** `install.sh`/`ensure-ready.sh` set the security and isolation overrides above
explicitly (not relying on any compile-time default), and `paarth-omni doctor`
asserts every one of them on every run — since an OmniRoute upgrade or an operator
touching the OmniRoute config directly could silently revert them.

### G8 — Accounting + compatibility: **Install/version PASS; accounting is Phase-1B-relevant only, and limited**
Version pinning is clean: `omniroute@3.8.49` is a real published npm package
(`package.json` `"version": "3.8.49"`, confirmed publish workflow to the public
registry) — `npm install omniroute@3.8.49` is the exact pin for `install.sh`.
Its engine range rejects the machine's default Node 20, so installation records
the verified Node 22.22.2+/24–26 executable and prepends that exact runtime to the
gateway child's `PATH`; otherwise the CLI can pass its check and spawn Next.js
under a different, unsupported `node` binary.

Accounting is weaker than the spec assumed, relevant only once Phase 1B is
considered: no usage route accepts a timezone or UTC-offset parameter anywhere
(`grep` for "timezone"/"tz" across `src/lib/db/usageAnalytics.ts` and usage
routes returned nothing) — all date bucketing is raw SQLite `DATE(timestamp)`.
No single route joins BOTH a specific connection/combo AND a specific day at once
(`getDailyCostRows` buckets by date+provider+model only;
`getAccountCostRows` buckets by connection+provider+model but isn't date-bucketed)
— a true "per-day spend for this specific combo" figure would require client-side
joining across both. Billing class (free/paid/local, overage-enabled) is not an
explicit field on any provider registry entry — it must be derived by replicating
OmniRoute's own hardcoded classification sets
(`NOAUTH_PROVIDERS`/`OAUTH_PROVIDERS`/`LOCAL_PROVIDERS`/`APIKEY_PROVIDERS`,
`FREE_APIKEY_PROVIDER_IDS`, `KNOWN_MODEL_PRICING.isFree`) rather than reading one
value. **Decision:** none of this blocks Phase 1A (it ships with a `spend:
unavailable` honesty label per I15/T9, exactly as the spec already designed for).
It is recorded here so Phase 1B's LLD addendum starts from the real API shape
instead of the spec's assumption, and so `compat.json` (I9) flags that this
classification-replication logic must be re-verified on every OmniRoute version
bump (the constant sets are hardcoded, not queryable — they can silently drift).

## 3. Six pre-existing conflicts (2026-07-30 recon, still valid, folded into the LLD)

1. `paarth-switch` is file-presence-based → omni mode adds a sentinel file, not an
   enum value (§1 above).
2. Budget brake already exists (`paarth-cost-alerts`) → Phase 1B integrates with it,
   doesn't duplicate it.
3. SessionStart must stay network-free → `ensure-ready` only runs from
   `paarth-code`.
4. **[Corrected 2026-08-01 — supersedes the 2026-07-30 memory note]** Ollama is a
   provider-node, not a special-cased registry entry — but the slug is
   **`ollama-local`** (`src/shared/constants/providers/local.ts`,
   `localDefault: "http://localhost:11434/v1"`), **not** `g4f-ollama` as the prior
   recon recorded. Verified directly against the registry source: `g4f-ollama`
   (`src/shared/constants/providers/apikey/gateways.ts`) is a **hosted, rate-limited
   (5 req/min) third-party gateway** to Ollama via g4f.space's reverse proxy — it
   is not a connection to a locally-running Ollama instance at all, and using it
   for L3 would silently break the spec's entire "offline floor" guarantee (I1)
   the first time g4f.space's free tier is exhausted or unreachable. `ollama-local`
   requires its own connection entry pointing at `http://localhost:11434/v1`
   (configured, not zero-setup) — see LLD §5.
5. OmniRoute's field is `compressionMode`, not `compression`.
6. `opencode-zen` doesn't exist in the provider registry → drop from `paarth-dev`
   L2; confirmed real replacements: `qoder`, `zai`/`zai-web`, `cerebras`,
   `deepseek` (all require real API keys despite "free" labeling).

## 4. Final gate disposition (supersedes the spec's speculative table)

| Gate | Spec's assumed disposition | Actual verdict this session | Phase 1A impact |
|---|---|---|---|
| G1 Replay | blocks 1A if failed | **PASS** | ship as designed |
| G2 Alias | continuity-only fallback if failed | **PASS** (model_combo_mappings) | live braking + Phase 1B unblocked (still needs its own approval + 1-day-live gate) |
| G3 Strategy | Design C fallback if unsupported | **PASS**, native `compositeTiers` available for Phase 2 | flat combos for 1A, richer nesting deferred |
| G4 Catalog | drop incapable providers | **PASS**, requires an explicit derivation function (no single flag) | build the derivation function, re-verify on OmniRoute upgrade |
| G5 Correlation | honest global statusline fallback | **FAILS as spec'd**, exactly the fallback the spec designed for | `PAARTH_SESSION_ID`/`PAARTH_BACKEND` fully functional; statusline shows `last global:` |
| G6 Hooks | warn-only if unverified | **PASS**, confirmed live | `continue:false` + `ANTHROPIC_CUSTOM_HEADERS` both usable exactly as spec'd |
| G7 Security | blocks 1A if unachievable | **PASS**, but only if 5 explicit overrides are forced (table in §2) | install.sh/doctor must force + assert these every run |
| G8 Accounting/Compat | may block 1B without blocking 1A | version pin **PASS**; accounting weaker than assumed | zero Phase 1A impact; documented for Phase 1B's own gate |

## 5. What Phase 1A actually ships, given the above

Everything in the spec's §C Phase 1A list, unchanged in shape, with these concrete
adjustments baked in: omni mode as a sentinel file (not enum); alias implemented
via one `model_combo_mappings` row named `paarth-active`, repointed live on
`combo cheap|dev`; provider ladder uses the corrected slugs (`ollama-local` for
genuine local Ollama — not `g4f-ollama`, which is a rate-limited hosted gateway,
not a local connection — and no `opencode-zen`); five explicit OmniRoute config
overrides forced and doctor-checked every run; capability-membership derivation
function built explicitly rather than assumed; session correlation honestly
degrades to global statusline.

## 6. LLD requirements (implemented)

- `~/.paarth/omni/config.json` contains the five G7 overrides, separate client
  and management credentials, and the stored `alias_mapping_id`.
- `ensure-ready.sh` implements the G4 capability-membership derivation against
  live combo, provider, and model-catalog responses.
- Doctor checks the G2 residual risk: mapping `comboId` drift caused by an
  out-of-band edit.
- The Phase 1B interface stub records the existing `paarth-cost-alerts`
  integration point; Phase 1B itself remains deferred.

---
**Implementation status:** the approved Phase 1A file set now exists. Promotion
to live use still requires real provider/model configuration and the activation
drill described in the LLD; that operational gate is not replaced by mocks.
