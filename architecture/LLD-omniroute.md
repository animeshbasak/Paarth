# LLD — PAARTH × OmniRoute Integration (Phase 1A only)

Status: **IMPLEMENTED with 7 amendments (2026-08-01); real-provider activation pending** — amendments applied inline,
marked `Amendment N` at each point they modify: (1) D6/G3 consistency — D6 amended
to Design-C form, context-fit explicitly deferred to Phase 2 (§8); (2) SessionStart
validation scope written down explicitly (§3a); (3) `ensure-ready`/doctor assert
resolution through the priority-ordered resolver path, not just the mapping row
(§4, §6); (4) L2 API-key prerequisite documented for `reference.md` +
`INITIAL_PASSWORD` gets file-permission + masking treatment (§2, §8).
Phase 1A is implemented and covered by `test/test-omniroute.sh`; amendment 5 records
the corrected v3.8.49 CLI/API contract discovered while turning the mocks into real
contract tests, amendment 6 closes cross-instance runtime/env leakage, and amendment
7 makes explicit restart intent process-bound and readiness-gated.
Scope: Phase 1A (continuity) exclusively. Phase 1B (budget automation via
`routing_state`/`budget-state.json`) is out of scope here — see §9 for the
integration point Phase 1B will need, left as an interface stub only.

Read `HLD-omniroute.md` first — every decision below cites the gate verdict that
justifies it.

## 1. File tree

```
adapters/omniroute/
├── lib.sh               # shared platform adapter (I5: "ONE shared platform adapter" for
│                         #   proc_start_time/boot_id so launcher + supervisor compare the
│                         #   same representation) + flock helpers matching paarth-switch's
│                         #   existing convention. Sourced by every other script here.
├── install.sh          # npm install -g omniroute@3.8.49 (exact pin); idempotent
├── ensure-ready.sh      # I7 contract (§4 below)
├── supervisor.sh        # I4/I5/I6 singleton lease + GC + health-restart loop
├── combos.json          # source of truth for paarth-dev / paarth-cheap bodies
└── apply-combos.sh      # idempotent combo + model-combo-mapping provisioning

bin/paarth-omni          # status / up / down[--force] / doctor / combo / spend / statusline
bin/paarth-code           # ladder → register → supervisor ensure → ready-recheck → exec claude
bin/paarth-switch         # + omni sentinel detection (existing file extended, not rewritten)
bin/paarth-cost           # 1A: gateway spend line = "unavailable" (G8, honest) — display only
hooks/paarth-statusline.sh      # + cached global OmniRoute badge

hooks/paarth-session-start.py   # + omni validation (amendment 2, §3a below), continue:false stop (G6)
skills/omni-route/SKILL.md      # new
skills/paarth/SKILL.md          # + one table row (tier B, mandatory fable-parity) — additive only
test/test-omniroute.sh          # §8
install.sh                      # packages runtime into ~/.local/share/paarth/adapters/omniroute

architecture/HLD-omniroute.md   # this pair
architecture/LLD-omniroute.md

~/.paarth/omni/
├── enabled                     # empty sentinel file — presence = omni mode (mirrors ENV_FILE pattern)
├── config.json
├── compat.json                 # I9: omniroute_version + gate evidence + recorded_at
├── events.jsonl                # append-only, O_APPEND, rotated at 10MB under config.lock
├── route-state.json            # I19: {desired_route: dev|cheap, reason, changed_at}
├── gateway.pid
├── startup.marker                # short-lived, process-bound `up` intent; never a durable enable flag
├── supervisor.lock/               # ownership lease (I4) — a DIRECTORY, not a plain file (correction,
│   ├── pid                        #   2026-08-01): mkdir is atomic-create with zero external tool
│   ├── start                      #   dependency, needed because this lock must be acquired
│   └── boot                       #   non-blocking and held for the supervisor's whole lifetime,
│                                   #   which doesn't fit a transient flock fd well. Carries its own
│                                   #   identity (pid/proc_start_time/boot_id) for I5 staleness
│                                   #   checks — no separate supervisor.pid file. See lib.sh.
├── config.lock                   # mutation mutex (I4) — flock(2) via fd 9 when available, python3
│                                  #   fcntl fallback on macOS (stock macOS ships no `flock` command —
│                                  #   confirmed by this slice's smoke test), matching
│                                  #   bin/paarth-switch's existing atomic_write convention exactly
├── shutdown.marker              # I12; cleared only after a successful readiness-gated `up`
├── omniroute-data/              # isolated DB, server.env, keys, providers, logs
├── runtime-home/                # isolated HOME + gateway cwd; blocks ambient .env fallback
└── sessions/<uuid>.json (+ .notices)
```

## 2. `~/.paarth/omni/config.json` (defaults)

```json
{
  "enabled": false,
  "port": 20128,
  "embed_ws_proxy_port": 21131,
  "live_ws_port": 21132,
  "gateway_host": "127.0.0.1",
  "omniroute_data_dir": "~/.paarth/omni/omniroute-data",
  "runtime_home_dir": "~/.paarth/omni/runtime-home",
  "gateway_work_dir": "~/.paarth/omni/runtime-home",
  "alias_pattern": "paarth-active",
  "alias_mapping_id": null,
  "dev_combo_id": null,
  "cheap_combo_id": null,
  "client_api_key": null,
  "management_api_key": null,
  "pinned_omniroute_version": "3.8.49",
  "supervisor": {
    "poll_seconds": 15,
    "max_restarts_per_hour": 4,
    "grace_seconds": 120
  },
  "security_overrides": {
    "HOST": "127.0.0.1",
    "OMNIROUTE_SERVER_HOST": "127.0.0.1",
    "REQUIRE_API_KEY": true,
    "INITIAL_PASSWORD": "<generated by install.sh, never CHANGEME>",
    "CLOUD_URL": null,
    "semanticCacheEnabled": false
  },
  "combo_policy": {
    "compressionMode": "off",
    "STREAM_RECOVERY_ENABLED": true,
    "STREAM_RECOVERY_MIDSTREAM_ENABLED": false
  },
  "ollama_model": "qwen3-coder:30b",
  "ollama_fallback_model": "qwen2.5-coder:7b",
  "host_allowlist": ["<seeded with current hostname on first attested activation>"],
  "personal_device_attested": false
}
```

Two field-name corrections from the spec's original draft, per G7:
`security_overrides.HOST`/`OMNIROUTE_SERVER_HOST` (not a single `bind_host`) since
OmniRoute reads two separately-defaulting env vars; `combo_policy.compressionMode`
(not `compression`), per conflict #5.

**Amendment 4b — `INITIAL_PASSWORD` handling.** This value lives in
`config.json` alongside everything else, so it inherits the same treatment as the
gateway API token (I8/I15), not weaker: `install.sh` must `chmod 0600` on
`~/.paarth/omni/config.json` itself (the whole file, since the password is a field
within it, not a separate file) as part of writing it — verified by `doctor`
every run, same as any other credential-bearing file. `paarth-omni status` and
`paarth-omni doctor` must mask this field (`INITIAL_PASSWORD: "********"`) in all
output, identically to how the gateway API token is already masked in `env`
output (I8).

**Amendment 6 — process and sidecar isolation.** Port isolation alone is not an
instance boundary. OmniRoute persists providers, keys, passwords, usage, and
migrations below `DATA_DIR`, while its v3.8.49 CLI also attempts `.env` files in
`DATA_DIR`, the user's default `~/.omniroute`, the caller's current directory,
and the installed package root. Paarth therefore pins `DATA_DIR` to
`~/.paarth/omni/omniroute-data`, sets `HOME`/`XDG_CONFIG_HOME` to a private
`runtime-home`, launches from that directory, and sets OmniRoute's supported
`OMNIROUTE_CLI_SKIP_REPO_ENV=1`. No shared `.env` is read or copied.

The main API, embed WebSocket proxy, and live dashboard WebSocket listener are
three separate sockets. Defaults are `20128`, `21131`, and `21132`; this machine's
real activation uses API port `20129` because another checkout owns `20128`.
`PAARTH_OMNI_PORT`, `PAARTH_OMNI_EMBED_WS_PORT`, and
`PAARTH_OMNI_LIVE_WS_PORT` are validated as distinct ports before config is
written. The last two map to OmniRoute's documented `EMBED_WS_PROXY_PORT` and
`LIVE_WS_PORT` runtime variables.

## 3. `paarth-switch` extension (file-presence, not enum)

`cmd_status()` (bin/paarth-switch:263) currently checks `[[ -f "$ENV_FILE" ]]` for
local vs anthropic. Add, as the **first** check (omni takes precedence if enabled):

```bash
if [[ -f "$HOME/.paarth/omni/enabled" ]]; then
  echo "proxy: http://127.0.0.1:$(omni_port)"
  echo "model: paarth-active"
  echo "mode:  omni"
elif [[ -f "$ENV_FILE" ]]; then
  ...existing local branch unchanged...
else
  ...existing anthropic branch unchanged...
fi
```

`paarth-switch to omni` creates `~/.paarth/omni/enabled` (after the I14 personal-
device attestation prompt — refuses without it) and seeds `config.json` if absent.
`paarth-switch back` removes the sentinel only — per I16, this affects future
launches only and never touches the gateway/supervisor/registry while verified-live
omni sessions exist (checked via the same GC/identity logic as I5).

No second state store is invented — this is exactly the existing convention,
extended.

## 3a. SessionStart validation scope (amendment 2 — written down so it can't drift)

"Network-free" means exactly these three local, file/PID-only checks — nothing
more is ever added here, and any future change that adds a network call to this
hook is a scope violation of this LLD, not a bug fix:

1. **`shutdown.marker` absence** — `[[ -f ~/.paarth/omni/shutdown.marker ]]` → if
   present, surface the I12 message (`OmniRoute was force-stopped. Run:
   paarth-omni up`) via `additionalContext`, no gateway contact attempted.
2. **Supervisor identity liveness** — the same local, no-network identity check
   `supervisor.sh`'s GC loop already uses (I5): read `supervisor.lock/{pid,start,boot}`, compare
   `(pid, proc_start_time, boot_id)` against the current OS state via `/proc` or
   `ps`/`sysctl`. This confirms a supervisor process exists at all — it is not a
   gateway health check (no HTTP call), just "is the thing that's supposed to be
   running, running."
3. **Unread notices replay** — read `sessions/<uuid>.notices` for the current
   session's own uuid (from `PAARTH_SESSION_ID` in the hook's own env) and emit
   unread entries via `additionalContext`, marking them read. Never another
   session's notices file (I11).

If any of these three checks looks insufficient later (e.g. someone wants gateway
health surfaced at session start), that requires a new LLD amendment, not a silent
patch to this hook — the every-session-start latency contract depends on staying
local-only.

## 3b. Bootstrap & auth mechanism (amendment 5 — corrected against v3.8.49)

Forcing `REQUIRE_API_KEY=true` (G7) creates a bootstrap problem. Real-runtime
testing found that v3.8.49's packaged CLI is not a usable bootstrap authority:
its shipped legacy machine token is rejected by the outer auth policy, while the
modern derived machine token passes that layer but loses the loopback-locality
stamp required by the route-level management guard. Generated path-id commands
also fail to substitute `{id}`, and `model-combo-mappings` is absent from the
generated CLI/OpenAPI command set. Paarth therefore does not depend on the CLI
for key creation or routing writes.

`apply-combos.sh` uses OmniRoute's supported dashboard flow instead: it submits
the installer-generated password to `POST /api/auth/login` over loopback via
stdin, stores the session cookie in a temporary chmod-0600 jar, and creates both
keys through same-origin `POST /api/keys` calls. The cookie jar is removed on
exit, and neither password nor key response is logged. All later management uses
the documented HTTP routes directly:

- `client_api_key`: unscoped inference key injected into the external `claude`
  process as `ANTHROPIC_AUTH_TOKEN`.
- `management_api_key`: key with the `manage` scope, retained only in chmod-0600
  `config.json` and used by local adapter scripts for `/api/combos`,
  `/api/model-combo-mappings`, `/api/providers`, and `/api/settings/cache-config`.

On every reconciliation, persisted keys are first probed against their least-
privilege live endpoint (`/v1/models` for the client key and `/api/keys` for the
management key). A stale key is replaced through the same dashboard-session
bootstrap path, so database resets do not turn an otherwise idempotent `up` into
a manual config-repair exercise.

`src/lib/api/requireManagementAuth.ts` explicitly accepts valid API keys only when
their metadata carries the `manage` scope. The management key is masked by every
status/debug surface and is never exported by `paarth-code` or `paarth-switch env`.
This preserves least privilege: compromise of a Claude session exposes only its
inference credential, not the credential that can mutate provider or routing state.

## 4. `ensure-ready.sh` (I7 contract)

Sequence, each step hard-fails the whole check on failure:

1. **Process reachable** — contact `http://127.0.0.1:$PORT/api/health` within a
   short timeout. With `REQUIRE_API_KEY=true`, v3.8.49 returns HTTP 401 / `AUTH_001`
   before authentication; that is positive reachability evidence, not a restart
   signal.
2. **Authenticated health call** — same endpoint with the gateway's own API key
   (G7: `REQUIRE_API_KEY=true` is forced, so an unauthenticated call must be
   rejected — verify that too, as a security regression check).
3. **Model-selection check, asserted through the resolver path (amendment 3 —
   not just the row).** Mappings glob-match in *priority order*; reading our own
   row in isolation cannot detect a higher-priority pattern shadowing it (e.g. a
   stray `*` or `paarth-*` added by something else). Instead:
   `GET /api/model-combo-mappings` (list, not `/{id}`) → filter `enabled: true` →
   sort by `priority` descending (ties broken by insertion order, matching
   `resolveComboForModel`'s own order) → glob-match each `pattern` against the
   literal string `"paarth-active"` in that order, stopping at the first match —
   **exactly replicating `resolveComboForModel()`'s algorithm client-side**, since
   OmniRoute exposes no "dry-run resolve" endpoint. Assert the first match is our
   own `alias_mapping_id` AND its `comboId` equals `desired_route`'s stored combo
   id (`dev_combo_id` or `cheap_combo_id` per `route-state.json`). Fail loudly if
   a different, higher-priority row wins — this is a distinct failure mode from
   "our row has the wrong comboId" and must be logged/reported differently
   (`alias_shadowed` vs `alias_misrouted`).
4. **Combo body exists + ≥1 eligible target** — read the configured member list
   from management `GET /api/combos/{comboId}`, provider connections from
   management `GET /api/providers`, and OmniRoute's resolved capability catalog
   from authenticated `GET /v1/models`. A member is eligible when it has an
   active connection whose status is not terminal/quota-blocked, and the matching
   catalog model reports `capabilities.tool_calling == true`. This deliberately
   consumes OmniRoute's public resolved capability result instead of duplicating
   the private `getResolvedModelCapabilities` cascade in shell.
   Fail if zero members are eligible (per gate table: "zero eligible targets →
   block activation").
5. **Policy checks** — `compressionMode == "off"` on the combo,
   `semanticCacheEnabled == false` (global setting, `GET /api/settings/cache-config`),
   `STREAM_RECOVERY_ENABLED == true` / `STREAM_RECOVERY_MIDSTREAM_ENABLED == false`,
   all five G7 security overrides still in effect (re-read from the gateway's
   actual running config where an endpoint exposes it, else from the env the
   supervisor launched it with).

Required before every launch and after every supervisor restart, per I7. Since G2
passed, recovery is declared as soon as step 3 passes for the alias — there is no
G2-failed "every live session's pinned concrete combo" branch to satisfy (that
branch, and the T5b/T6c/T6d test variants built around it, are dropped from scope
per §8).

## 5. `apply-combos.sh` (idempotent provisioning)

Run once on first `paarth-omni up`, and idempotently on every subsequent `up`:

0. Refuse to provision while any required `provider_models` entry is unresolved;
   then verify the local Ollama server is reachable. Phase 1A uses an all-or-none
   configured ladder rather than silently dropping unresolved provider rows.
1. Bootstrap or reuse the separate client and manage-scoped keys described in
   §3b. Use the management key to set `semanticCacheEnabled=false` through
   `PUT /api/settings/cache-config`, then read it back before continuing.
2. **Verify (not create) the `ollama-local` connection first.** Unlike the other
   L2/L3 members, `ollama-local` is a per-instance connection pointed at
   `http://localhost:11434/v1` (`src/shared/constants/providers/local.ts`), not a
   zero-config global provider — `apply-combos.sh` must confirm a connection
   exists and is healthy (Ollama actually running locally with
   `config.json.ollama_model` pulled) before referencing it as a combo member,
   and fail with an actionable message if not, rather than silently building a
   combo whose L3 floor doesn't work.
3. Create-or-update `paarth-dev` combo (**`POST /api/combos`** — confirmed as the
   management-gated create endpoint; detail reads and updates also use
   `/api/combos/{id}` — if `dev_combo_id` is null in config, else `PUT` to reconcile drift) —
   top-level `strategy: "priority"`, `config: {compressionMode: "off"}`,
   `models` array using the confirmed member shape
   `{provider: "<registry id>", model: "<model id>"}`:
   `{provider: "claude", model: "<default via subscription>"}` (L0, oauth) →
   `{provider: "anthropic", model: "..."}` (L1, apikey) →
   `qoder`, `zai`, `zai-web`, `cerebras`, `deepseek` (L2, real API keys required
   despite "free" label per conflict #7) →
   `{provider: "ollama-local", model: "<config.json.ollama_model>"}` (L3,
   **corrected from `g4f-ollama`** — see HLD conflict #4 correction, 2026-08-01).
   `opencode-zen` is dropped per conflict #6.
4. Create-or-update `paarth-cheap` combo — same shape, L2+L3 members only.
5. Create-or-update the `model_combo_mappings` row: `pattern: "paarth-active"`,
   `comboId: dev_combo_id` (default), `enabled: true`. Store the returned mapping
   `id` in `config.json.alias_mapping_id` — this is required because repointing
   needs the row's own id, not just the pattern string.
6. Store `dev_combo_id`/`cheap_combo_id` in `config.json`.

All writes go through `config.lock` (I4) via one serialized transition function —
this is also what mitigates G2's residual no-CAS gap (§HLD G2).

## 6. Combo flip (`paarth-omni combo cheap|dev`)

```
config.lock:
  PUT /api/model-combo-mappings/{alias_mapping_id} {comboId: <cheap_or_dev_combo_id>}
  read back via the SAME resolver-path check as ensure-ready step 3 (§4) —
    not a bare GET /{id} — to confirm both (a) our row now has the new comboId
    AND (b) nothing of higher priority still shadows "paarth-active"
  write route-state.json {desired_route, reason: manual, changed_at}
  append events.jsonl {type: "alias_flip", from, to, ts}
```

On read-back mismatch (should be rare — single-row scalar update, but still
checked): do not update `route-state.json`, log `alias_flip_failed`, exit non-zero.
No rollback-to-last-known-good machinery is needed here (unlike the spec's original
G2-failed contingency design) since this is a single-column write, not a
multi-field body replacement.

## 7. `paarth-code` launcher

**Amendment 7 — explicit startup intent and readiness gate.** A durable
`shutdown.marker` means the supervisor must not restart merely because it still
exists, but deleting it before a successful start would erase the user's
force-stop intent on failed activation. `paarth-omni up` therefore writes a
short-lived `startup.marker` containing its PID, process start identity, boot id,
and creation time. The supervisor honors restart through a shutdown marker only
while that live, matching intent exists (120-second TTL as a final fallback), and
`down` removes any startup marker. `up` waits up to 60 seconds for gateway
reachability before provisioning, then clears `shutdown.marker` only after full
authenticated readiness succeeds. Failure preserves the shutdown marker and
removes startup intent.

Per I1's exact order:
1. Gateway ensure-ready (§4). On failure → walk local → direct → hard-fail
   (unchanged from spec, Paarth-side only).
2. Only after omni is selected: register session file
   `{session_id, pid, proc_start_time, boot_id, created_at, hostname, backend:
   "omni", model_selection: "paarth-active"}` (G2 passed, so `model_selection` is
   always the alias, never a concrete combo name — the spec's G2-failed variant of
   this field is not needed).
3. Start-or-join supervisor (I4/I5/I6, unchanged, Paarth-side only).
4. Final lightweight readiness recheck (§4, steps 1–3 only, cheap). On failure:
   remove registration, continue ladder.
5. `exec claude "$@"` (preserving every CLI argument supplied to `paarth-code`) with:
   - `ANTHROPIC_BASE_URL=http://127.0.0.1:$PORT`
   - `ANTHROPIC_MODEL=paarth-active`
   - `PAARTH_SESSION_ID=<uuid>`, `PAARTH_BACKEND=omni` (always, I11)
   - `ANTHROPIC_CUSTOM_HEADERS="X-Session-Id: <uuid>\nX-OmniRoute-Session-Id: <uuid>"`
     (confirmed syntax, G6b) — sent for both header names since G5 established
     `X-Session-Id` drives routing/session-affinity while `X-OmniRoute-Session-Id`
     is the one that reaches `call_logs.session_tag`; neither is currently
     queryable via any usage API route, so this is captured-but-not-actionable
     data, documented honestly, not a working per-session statusline feature.

## 8. Test plan adjustments (vs. spec §E)

Because **G2 passed**, drop every G2-failed conditional test variant the spec
wrote defensively:
- T5's "G2 failed" branch — not needed; only the alias-resolution branch runs.
- T5b's "concrete combo missing" branch — not needed.
- T6c's "G2 failed: route-state remains cheap for future launches only" branch —
  not needed; only the "G2 passed: `paarth-active` resolves to cheap" branch runs.
- **T6d is dropped entirely** — it exists solely to prove G2-failed multi-session
  recovery; with a working alias there's exactly one thing to restore (the mapping
  row), not N per-session pinned combos.

Everything else in the spec's §E Phase 1A test list (T1, T1b, T1c, T2, T3, T3b,
T4, T4b, T6, T6b, T7, T8, T9, T10, T11) applies unchanged, with two content edits:
- T2's launcher env assertion: always expect `ANTHROPIC_MODEL=paarth-active`
  (single branch, not the spec's two-branch table).
- T9's degraded-spend assertion stays exactly as spec'd (G8 confirms the honesty
  requirement is necessary, not hypothetical).

New test, not in the original spec, justified by this session's G2 residual-risk
finding: **T16 mapping-drift detection** — mock the mapping's `comboId` diverging
from `route-state.json`'s expectation (simulating an out-of-band edit) → `doctor`
must flag it as a failure, not silently trust the last-written value.

**Amendment 1 — D6/G3 consistency.** G3 *passed* (native `compositeTiers` and a
`context-optimized` strategy both exist), but §5 above deliberately keeps
`paarth-dev`/`paarth-cheap` as flat `priority` combos for the first ship
(simplicity over cleverness). The spec's drill D6 ("G3 acceptance ladder incl.
oversized-request context-fit if A/B") cannot pass against a flat combo — it
asserts behavior that only a context-aware strategy would exhibit. Resolution:
**D6 is amended to its Design-C form for Phase 1A** — walk the flat priority
ladder L0→L1→L2→L3 and confirm ordering only, with no context-fit assertion.
Context-fit (`context-optimized` strategy + the independent request-size
compatibility filter, both confirmed available in §HLD G3) is explicitly deferred
to Phase 2, alongside `compositeTiers`, and both should be named specifically
(not just "context-fit if A/B" as the spec's conditional wording had it, since
the condition already resolved: G3 passed, we chose not to use it yet) in the
Phase 2 roadmap note in `reference.md` (§ below).

**Amendment 4a — provider API-key prerequisite.** `docs/reference.md` includes a
setup-prerequisite section stating
plainly: the L2 "free" providers (`qoder`, `zai`, `zai-web`, `cerebras`,
`deepseek`) require real API keys despite the "free" label (conflict #7) —
their provider connections and exact model ids must be configured before
provisioning. `apply-combos.sh` refuses unresolved placeholders, while
`ensure-ready.sh` blocks activation if all configured connections become
inactive/quota-blocked or all matching catalog models lack tool calling.

## 9. Phase 1B interface stub (not implemented; recorded so 1B's own LLD addendum starts here)

- Brake trigger integrates with **existing** `bin/paarth-cost-alerts` /
  `~/.paarth/auto-downgrade.flag` (conflict #2) — Phase 1B's supervisor budget loop
  reads that flag rather than reimplementing threshold logic.
- Per-day-per-combo spend requires client-side joining `getDailyCostRows`
  (date+provider+model) against `getAccountCostRows` (connection+provider+model,
  not date-bucketed) — no single OmniRoute route does this (G8a).
- Billing-class check must replicate `NOAUTH_PROVIDERS`/`OAUTH_PROVIDERS`/
  `LOCAL_PROVIDERS`/`APIKEY_PROVIDERS` + `FREE_APIKEY_PROVIDER_IDS` +
  `KNOWN_MODEL_PRICING.isFree` (G8b) — flagged in `compat.json` for re-verification
  on every OmniRoute version bump, since these are hardcoded constants, not a
  queryable field.
- Timezone-aware rollover (`budget_timezone`, default Asia/Kolkata) must be done
  in Paarth's own code — OmniRoute's `DATE(timestamp)` bucketing has no timezone
  parameter anywhere (G8a).

## 10. Phase 1A completion and activation gate

The implementation gate is satisfied locally: the OmniRoute contract suite,
repository shell suite, routing bench, skill/catalog validation, syntax checks,
and Memory-OS pytest suite are green. The contract suite uses deterministic
mocked OmniRoute externals, while still executing the real PAARTH adapter,
launcher, hooks, installer-resolution, statusline, and cost code.

Live activation is a separate operational gate and remains open: install the
pinned gateway, configure real provider credentials and exact model ids, run
drills D1–D9, D11, and D12 against the real gateway, then observe one normal
working day before authorizing Phase 1B. Remote Linux CI was not executed from
this local session; the repository CI matrix remains responsible for that
cross-platform proof. D10's G2-failed launch-time variant stays replaced by its
G2-passed live-flip form, per §8.

---
**Implementation receipt:** Phase 1A code is present in the file tree above and its
contract suite covers switching, launcher fallback, readiness, supervision,
notices, shutdown recovery, installed runtime resolution, statusline, and cost
honesty. Live-provider activation remains open; Phase 1B and Phase 2 remain
explicitly deferred.
