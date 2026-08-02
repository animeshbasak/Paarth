# Paarth × OmniRoute — Build Status

**Date:** 2026-08-01  
**Scope:** Phase 1A continuity integration  
**Runtime:** OmniRoute 3.8.49

## What is being built

Paarth is gaining a managed `omni` backend alongside its existing Anthropic and
local modes. In this mode, `paarth-code` launches Claude Code through a local
OmniRoute gateway. The gateway owns a priority ladder: subscription/OAuth,
authenticated API providers, free cloud coders, and finally local Ollama. The
user-facing contract is continuity: provider failures before a response begins
may fall through the ladder, but once response bytes or tool-use blocks have
been emitted, the turn is never silently replayed.

The integration also owns the operational boundary around that gateway. Paarth
persists an exact OmniRoute version, keeps the gateway on loopback with API-key
authentication, assigns the `paarth-active` model alias to either a `dev` or
`cheap` combo, supervises the process, registers sessions, and exposes status,
doctor, readiness, combo-switch, and shutdown commands. Phase 1A is deliberately
about continuity and safe lifecycle management; budget automation is Phase 1B.

## Done and verified

### Architecture and contract work

- Reconciled the design against the installed OmniRoute 3.8.49 source rather
  than assuming undocumented CLI commands.
- Confirmed the real combo/mapping API, capability/readiness signals, stream
  replay boundary, auth behavior, and the session-correlation limitation.
- Recorded the design in [HLD-omniroute.md](HLD-omniroute.md) and
  [LLD-omniroute.md](LLD-omniroute.md).

### Paarth implementation

- Added the OmniRoute adapter: installer, readiness gate, supervisor, shared
  platform/process identity helpers, combo definitions, and idempotent
  provisioning.
- Added `bin/paarth-omni` lifecycle/doctor/combo/status surfaces and
  `bin/paarth-code` as the managed Claude Code launcher.
- Added `omni` backend detection to `paarth-switch`, session-start validation,
  statusline integration, and honest “gateway spend unavailable” reporting.
- Added protected config/event/session state under `~/.paarth/omni/` with
  0600/0700 permissions and no credential printing in diagnostics.

### Runtime isolation and lifecycle

- Pinned OmniRoute to Node `>=22.22.2 <23` or `>=24 <27` and recorded the exact
  verified Node runtime for child processes.
- Isolated the SQLite database, generated secrets, provider state, and logs in
  `~/.paarth/omni/omniroute-data/`.
- Isolated the gateway `HOME`, `XDG_CONFIG_HOME`, and working directory in
  `~/.paarth/omni/runtime-home/`, and enabled OmniRoute's supported
  `OMNIROUTE_CLI_SKIP_REPO_ENV=1` switch. This prevents ambient `.env` files
  from another OmniRoute checkout from becoming part of this instance.
- Assigned distinct sockets: API `20129` for this machine, embed WebSocket
  `21131`, and live WebSocket `21132`. The unrelated gateway on `20128` was not
  modified.
- Added process-bound `startup.marker` intent. A durable shutdown marker is
  cleared only after a readiness-gated `up`; a failed start preserves the
  force-stop state. `up` now waits for gateway reachability before provisioning.

### Authentication and provisioning

- Replaced the unreliable v3.8.49 CLI key-bootstrap path with the supported
  same-origin dashboard-session flow: login, temporary 0600 cookie jar, scoped
  management/client key creation, cleanup.
- Added regression coverage for CLI bootstrap rejection, cookie/origin
  requirements, password non-disclosure, stale-key reconciliation, unresolved
  models, inactive/quota-blocked providers, and tool-calling capability gates.
- The adapter refuses to fabricate model IDs. Combos are not written until the
  configured provider models and local floor are genuinely resolvable.

### Tests

The adapter suite now includes the original lifecycle/provisioning coverage plus
new process-isolation and auxiliary-port assertions. The newly added assertions
pass, including a real supervisor-spawn check that verifies private `HOME`,
private working directory, package-env suppression, and the two sidecar ports.
The last complete baseline was 64/64 before these two additional isolation
assertions; the final full-suite rerun still needs to be captured after the
latest documentation/runtime changes.

Previously recorded repository gates were green: CI reported 80 passing tests
with 5 skips, and the classifier bench reported 59/59 with average 0.998. Those
two gates should be rerun before calling this slice complete.

## Pending before activation

### P0 — rotate the exposed dashboard password

One failed foreground diagnostic command used zsh word-splitting incorrectly and
echoed the persisted password-bearing command line in its error output. The
gateway did not start from that command, but the password must be treated as
compromised. It needs to be rotated through OmniRoute's supported
`reset-password --password-stdin` path, then the protected Paarth config and
future provisioning flow must use the new value. No secret should be printed or
committed.

### P0 — authenticate the real provider ladder

The dedicated Paarth database currently has zero authenticated provider
connections, and the local Ollama service/model is not available. The eight
planned provider entries therefore remain an activation gate: `claude`,
`anthropic`, `qoder`, `zai`, `zai-web`, `cerebras`, `deepseek`, and
`ollama-local`. Exact model IDs and tool-calling capability must come from the
authenticated live catalog; they must not be guessed.

To clear this gate, authenticate the desired providers in the Paarth dashboard,
choose exact tool-capable model IDs, start Ollama on `localhost:11434`, and pull
the selected local model. Then rerun `paarth-omni up` so keys, combos, the
`paarth-active` mapping, and readiness are reconciled in the isolated database.

### P1 — perform the clean live verification

After password rotation, start through Paarth's supervisor path (not a manually
expanded zsh command) and verify all of the following: API reachability on
`20129`, authenticated health, listeners on `21131`/`21132`, no package or
shared-home `.env` load, no restart loop, and a successful `ensure-ready` after
provider activation. Keep the unrelated `20128` gateway untouched.

### P1 — rerun repository gates

Capture the complete final output and exit status for
`bash test/test-omniroute.sh`, `python3 test/run-ci.py --timeout 120`, and
`bash bench/run.sh`. Run the relevant Python tests/ruff checks for any files
outside the adapter that were already dirty before this slice. Do not claim the
integration is activated until these checks and the live readiness observation
are green.

## Explicitly deferred

- Phase 1B budget automation, automatic downgrade integration, and per-combo
  spend accounting remain out of scope.
- OmniRoute's usage API does not currently expose a queryable per-session filter;
  Paarth records correlation headers honestly but the statusline remains global.
- No external provider credentials, Ollama installation, model download, commit,
  push, or pull request has been performed as part of this work.

## Current decision

**Code status:** Phase 1A implementation substantially complete.  
**Runtime status:** Not activated; provider readiness is blocked.  
**Security status:** Password rotation required before any further gateway use.  
**Next safe action:** rotate the password, then authenticate providers and run the
clean supervisor/readiness verification.

