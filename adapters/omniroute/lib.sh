#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# PAARTH — OmniRoute adapter shared library
# Sourced by install.sh, ensure-ready.sh, supervisor.sh, apply-combos.sh, and
# bin/paarth-omni / bin/paarth-code.
#
# This is the "ONE shared platform adapter" invariant I5 requires: every process
# that compares proc_start_time/boot_id MUST go through the functions here, or
# staleness detection between the launcher and the supervisor can disagree.
# See architecture/LLD-omniroute.md §1/§4 and architecture/HLD-omniroute.md.
# ─────────────────────────────────────────────────────────────────────────────

# Guard against double-sourcing.
if [[ -n "${PAARTH_OMNI_LIB_LOADED:-}" ]]; then return 0 2>/dev/null || exit 0; fi
PAARTH_OMNI_LIB_LOADED=1

OMNI_HOME="${PAARTH_OMNI_HOME:-$HOME/.paarth/omni}"
OMNI_CONFIG="$OMNI_HOME/config.json"
OMNI_COMPAT="$OMNI_HOME/compat.json"
OMNI_EVENTS="$OMNI_HOME/events.jsonl"
OMNI_ROUTE_STATE="$OMNI_HOME/route-state.json"
OMNI_GATEWAY_PID="$OMNI_HOME/gateway.pid"
# Supervisor identity lives INSIDE the lease directory itself
# ($OMNI_SUPERVISOR_LOCK/{pid,start,boot}) — no separate supervisor.pid file,
# so there is exactly one place identity can be written (I4: "no component
# writes state files through any other path").
OMNI_SUPERVISOR_LOCK="$OMNI_HOME/supervisor.lock"
OMNI_CONFIG_LOCK="$OMNI_HOME/config.lock"
OMNI_SHUTDOWN_MARKER="$OMNI_HOME/shutdown.marker"
OMNI_STARTUP_MARKER="$OMNI_HOME/startup.marker"
OMNI_SESSIONS_DIR="$OMNI_HOME/sessions"
OMNI_EVENTS_MAX_BYTES="${PAARTH_OMNI_EVENTS_MAX_BYTES:-10485760}"
[[ "$OMNI_EVENTS_MAX_BYTES" =~ ^[0-9]+$ ]] || OMNI_EVENTS_MAX_BYTES=10485760

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
omni_ok()   { echo -e "${GREEN}✓${NC} $*" >&2; }
omni_info() { echo -e "${CYAN}→${NC} $*" >&2; }
omni_warn() { echo -e "${YELLOW}!${NC} $*" >&2; }
omni_err()  { echo -e "${RED}✗${NC} $*" >&2; }

# ── platform detection ───────────────────────────────────────────────────────
omni_platform() {
  case "$(uname -s)" in
    Darwin) echo "macos" ;;
    Linux)  echo "linux" ;;
    *)      echo "unknown" ;;
  esac
}

# ── boot_id: stable identifier of the CURRENT OS boot (I5) ─────────────────
# Used to detect "same pid, but the machine rebooted since this session file
# was written" — a case bare pid-liveness checks cannot catch.
omni_boot_id() {
  case "$(omni_platform)" in
    linux)
      if [[ -r /proc/sys/kernel/random/boot_id ]]; then
        cat /proc/sys/kernel/random/boot_id
        return 0
      fi
      ;;
    macos)
      # No native boot_id on macOS. kern.boottime is stable across the current
      # boot and changes on every reboot — hash it into a compact stable token
      # so the on-disk representation looks the same shape as Linux's boot_id.
      local raw
      raw="$(sysctl -n kern.boottime 2>/dev/null)"
      if [[ -n "$raw" ]]; then
        if command -v shasum >/dev/null 2>&1; then
          echo -n "$raw" | shasum -a 256 | awk '{print $1}'
          return 0
        elif command -v sha256sum >/dev/null 2>&1; then
          echo -n "$raw" | sha256sum | awk '{print $1}'
          return 0
        fi
      fi
      ;;
  esac
  omni_err "omni_boot_id: could not determine a stable boot identifier on this platform"
  return 1
}

# ── proc_start_time: same representation on both launcher and supervisor ───
# Returns an opaque, platform-consistent string. Never compared ACROSS
# platforms/machines — only used to detect PID reuse on the SAME host, so the
# exact format doesn't need to be jiffies-vs-wallclock portable, only stable
# and comparable to itself over the life of one process.
omni_proc_start_time() {
  local pid="$1"
  case "$(omni_platform)" in
    linux)
      # Field 22 of /proc/<pid>/stat is start time in clock ticks since boot —
      # combined with boot_id this uniquely identifies "this process, this boot".
      # The comm field (2nd, in parens) can itself contain spaces/parens, so
      # split from the LAST ')' rather than by naive field position.
      local stat_line
      stat_line="$(cat "/proc/$pid/stat" 2>/dev/null)" || return 1
      [[ -z "$stat_line" ]] && return 1
      local after_comm="${stat_line##*) }"
      # after_comm now starts at field 3 (state); field 22 overall = field 20
      # of after_comm (22 - 2 consumed by pid + "(comm)" pair... use awk for
      # correctness instead of manual offset arithmetic).
      awk -v s="$after_comm" 'BEGIN{n=split(s,a," "); print a[20]}'
      ;;
    macos)
      # `ps -o lstart=` gives an absolute wall-clock start time string, stable
      # for the life of the process, unique enough combined with the pid.
      ps -o lstart= -p "$pid" 2>/dev/null | sed 's/^ *//;s/ *$//'
      ;;
    *)
      return 1
      ;;
  esac
}

omni_pid_alive() {
  local pid="$1"
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

# A shutdown marker blocks autonomous restarts. `paarth-omni up` writes this
# short-lived, process-bound intent so the supervisor may perform exactly the
# explicitly requested startup without deleting shutdown.marker prematurely.
# A stale/crashed up process never leaves a durable bypass: the supervisor
# validates a live PID, a 120-second TTL, and process-start/boot identity when
# the host exposes them before honoring the marker.
omni_write_startup_intent() {
  local tmp="${OMNI_STARTUP_MARKER}.tmp.$$" start boot created_at
  start="$(omni_proc_start_time "$$" 2>/dev/null || true)"
  # PID + start time is sufficient to reject PID reuse. boot_id is additional
  # defense when the host exposes it; sandboxed macOS processes may deny
  # kern.boottime, which must not make an explicit startup impossible.
  boot="$(omni_boot_id 2>/dev/null || true)"
  created_at="$(date -u +%s)"
  jq -n --arg pid "$$" --arg start "$start" --arg boot "$boot" --arg created "$created_at" \
    '{pid:($pid|tonumber), proc_start_time:$start, boot_id:$boot, created_at:($created|tonumber)}' > "$tmp"
  chmod 600 "$tmp"
  mv "$tmp" "$OMNI_STARTUP_MARKER"
}

omni_startup_intent_live() {
  [[ -f "$OMNI_STARTUP_MARKER" ]] || return 1
  local pid start boot created_at now
  pid="$(jq -r '.pid // empty' "$OMNI_STARTUP_MARKER" 2>/dev/null || true)"
  start="$(jq -r '.proc_start_time // empty' "$OMNI_STARTUP_MARKER" 2>/dev/null || true)"
  boot="$(jq -r '.boot_id // empty' "$OMNI_STARTUP_MARKER" 2>/dev/null || true)"
  created_at="$(jq -r '.created_at // empty' "$OMNI_STARTUP_MARKER" 2>/dev/null || true)"
  now="$(date -u +%s)"
  if [[ -z "$pid" || ! "$created_at" =~ ^[0-9]+$ || $((now - created_at)) -gt 120 ]] \
      || ! omni_pid_alive "$pid" \
      || { [[ -n "$start" ]] && omni_is_stale "$pid" "$start" "$boot"; }; then
    rm -f "$OMNI_STARTUP_MARKER"
    return 1
  fi
  return 0
}

# ── session/process identity staleness (I5) ─────────────────────────────────
# Args: pid, recorded_proc_start_time, recorded_boot_id
# Returns 0 (stale) or 1 (live) — bash exit-code convention, so callers write
#   if omni_is_stale "$pid" "$st" "$bid"; then ... reap ...; fi
omni_is_stale() {
  local pid="$1" recorded_start="$2" recorded_boot="$3"
  if ! omni_pid_alive "$pid"; then
    return 0 # pid gone -> stale
  fi
  local current_start current_boot
  current_start="$(omni_proc_start_time "$pid")"
  current_boot="$(omni_boot_id)"
  if [[ "$current_start" != "$recorded_start" ]]; then
    return 0 # pid reused by a different process -> stale
  fi
  if [[ -n "$recorded_boot" && "$current_boot" != "$recorded_boot" ]]; then
    return 0 # same pid+start_time but different boot (vanishingly unlikely
              # alongside the start_time check, kept for defense-in-depth) -> stale
  fi
  return 1 # live
}

# ── config.lock: short-lived mutation mutex (I4) ────────────────────────────
# Matches bin/paarth-switch's existing atomic_write convention exactly: flock
# CLI when available (Linux), python3 fcntl fallback (Darwin — stock macOS
# ships no `flock` command at all; confirmed by this slice's own smoke test).
# Usage: omni_with_lock <lockfile> <command...>
omni_with_lock() {
  local lockfile="$1"; shift
  touch "$lockfile" 2>/dev/null || true
  if command -v flock >/dev/null 2>&1; then
    (
      flock -x 9
      "$@"
    ) 9>"$lockfile"
  else
    python3 - "$lockfile" "$@" <<'PY'
import fcntl, os, sys, subprocess
lock = sys.argv[1]
cmd = sys.argv[2:]
fd = os.open(lock, os.O_RDWR | os.O_CREAT, 0o644)
try:
    fcntl.flock(fd, fcntl.LOCK_EX)
    sys.exit(subprocess.run(cmd).returncode)
finally:
    fcntl.flock(fd, fcntl.LOCK_UN)
    os.close(fd)
PY
  fi
}

# ── supervisor.lock: long-lived singleton ownership LEASE (I4) ─────────────
# Deliberately NOT the flock-based helper above: this lock must be acquired
# non-blocking, held for the supervisor's entire process lifetime (long after
# this function returns), and carry identity (pid/start_time/boot_id) so a
# dead-owner lease can be reclaimed (I5) — none of which a transient flock fd
# fits well, and flock isn't portable to stock macOS anyway. `mkdir` is
# atomic-create on every POSIX filesystem with zero external dependency, which
# is why this one lock uses a directory instead of bin/paarth-switch's usual
# plain-file convention; config.lock above still follows that convention.
# Returns 0 (acquired) or 1 (already held by a live owner).
omni_try_acquire_lease() {
  local leasedir="$1"
  if mkdir "$leasedir" 2>/dev/null; then
    omni_write_lease_identity "$leasedir"
    return 0
  fi
  # BUG FIX (found by test/test-omniroute.sh T4a, 2026-08-01): pid/start/boot
  # are three separate, non-atomic writes. Checking only "pid non-empty" left
  # a real window where a concurrent reader saw pid=<live> but start="" and
  # wrongly concluded staleness (mismatched start), stealing a live lease.
  # Fix: a `.complete` marker is the LAST thing omni_write_lease_identity
  # writes; nothing is trusted (staleness-checked OR reclaimed) until it
  # exists — except a genuinely dead partial-write owner, handled below so a
  # crash mid-write can still be recovered.
  if [[ ! -f "$leasedir/.complete" ]]; then
    local partial_pid
    partial_pid="$(cat "$leasedir/pid" 2>/dev/null || echo "")"
    if [[ -n "$partial_pid" ]] && ! omni_pid_alive "$partial_pid"; then
      rm -rf "$leasedir"
      if mkdir "$leasedir" 2>/dev/null; then
        omni_write_lease_identity "$leasedir"
        return 0
      fi
    fi
    return 1
  fi
  local pid start boot
  pid="$(cat "$leasedir/pid" 2>/dev/null || echo "")"
  start="$(cat "$leasedir/start" 2>/dev/null || echo "")"
  boot="$(cat "$leasedir/boot" 2>/dev/null || echo "")"
  if [[ -z "$pid" ]] || omni_is_stale "$pid" "$start" "$boot"; then
    rm -rf "$leasedir"
    if mkdir "$leasedir" 2>/dev/null; then
      omni_write_lease_identity "$leasedir"
      return 0
    fi
  fi
  return 1
}

omni_write_lease_identity() {
  local leasedir="$1"
  echo "$$" > "$leasedir/pid"
  omni_proc_start_time "$$" > "$leasedir/start"
  omni_boot_id > "$leasedir/boot" 2>/dev/null || : > "$leasedir/boot"
  : > "$leasedir/.complete"
}

omni_release_lease() {
  local leasedir="$1"
  local pid; pid="$(cat "$leasedir/pid" 2>/dev/null || echo "")"
  # Only release a lease we actually own — never delete another live owner's.
  if [[ "$pid" == "$$" ]]; then
    rm -rf "$leasedir"
  fi
}

# ── append-only event log (I4: single-line <=4KB via O_APPEND) ──────────────
omni_rotate_events_if_needed() {
  [[ -f "$OMNI_EVENTS" ]] || return 0
  local size
  size="$(wc -c < "$OMNI_EVENTS" 2>/dev/null | tr -d ' ' || echo 0)"
  [[ "$size" =~ ^[0-9]+$ ]] || size=0
  (( size >= OMNI_EVENTS_MAX_BYTES )) || return 0

  # Recheck under config.lock so concurrent rotators cannot both move the same
  # file. Deliberately do not recreate events.jsonl after mv: an unlocked
  # O_APPEND writer racing the rotation either lands wholly in the rotated file
  # or atomically creates the new active file; there is no truncate window that
  # could erase its record.
  omni_with_lock "$OMNI_CONFIG_LOCK" bash -c '
    set -euo pipefail
    events="$1"; limit="$2"
    [[ -f "$events" ]] || exit 0
    size="$(wc -c < "$events" | tr -d " ")"
    (( size >= limit )) || exit 0
    stamp="$(date -u +%Y%m%dT%H%M%SZ)"
    mv "$events" "${events}.${stamp}.$$"
  ' _ "$OMNI_EVENTS" "$OMNI_EVENTS_MAX_BYTES"
}

omni_log_event() {
  local json="$1"
  # BUG FIX (found by test/test-omniroute.sh T8, 2026-08-01): every caller
  # built its event with `jq -n` WITHOUT `-c`, so events were pretty-printed
  # multi-line JSON, not the single-line JSONL the format (and I4's "single-
  # line <=4KB via O_APPEND, no lock needed" atomicity guarantee) requires —
  # broken even with one writer, and corrupting under concurrent writers.
  # Fixed at the single choke point rather than in every call site, so a
  # future caller can't reintroduce the bug by forgetting `-c`.
  local compact
  compact="$(printf '%s' "$json" | jq -c . 2>/dev/null)" || compact="$json"
  local size
  size=${#compact}
  if (( size > 4096 )); then
    omni_warn "omni_log_event: event exceeds 4KB (${size}B), recording a bounded summary"
    local event_type event_ts
    event_type="$(printf '%s' "$compact" | jq -r '.type // "oversize_event"' 2>/dev/null || echo oversize_event)"
    event_ts="$(printf '%s' "$compact" | jq -r '.ts // empty' 2>/dev/null || echo '')"
    compact="$(jq -cn --arg type "$event_type" --arg ts "$event_ts" --argjson original_bytes "$size" \
      '{type:$type, ts:(if $ts == "" then null else $ts end), truncated:true, original_bytes:$original_bytes}')"
  fi
  omni_rotate_events_if_needed
  printf '%s\n' "$compact" >> "$OMNI_EVENTS"
}

# ── session GC + counting (I5) — shared by supervisor.sh and bin/paarth-omni ─
# (status/down need the same live count and staleness rules the supervisor's
# GC loop uses; duplicating this logic in two places would let them drift.)
omni_gc_sessions() {
  local f pid start boot
  shopt -s nullglob
  for f in "$OMNI_SESSIONS_DIR"/*.json; do
    pid="$(jq -r '.pid // empty' "$f" 2>/dev/null)"
    start="$(jq -r '.proc_start_time // empty' "$f" 2>/dev/null)"
    boot="$(jq -r '.boot_id // empty' "$f" 2>/dev/null)"
    [[ -z "$pid" ]] && continue
    if omni_is_stale "$pid" "$start" "$boot"; then
      omni_log_event "$(jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg f "$(basename "$f")" \
        '{type: "session_reaped", ts: $ts, session_file: $f}')"
      rm -f "$f"
    fi
  done
  shopt -u nullglob
}

omni_live_session_count() {
  local count=0 f
  shopt -s nullglob
  for f in "$OMNI_SESSIONS_DIR"/*.json; do
    count=$((count + 1))
  done
  shopt -u nullglob
  echo "$count"
}

# ── shared alias-resolution check (I20/G2 resolver-path verification) ──────
# BUG FIX CONTEXT (found by test/test-omniroute.sh, 2026-08-01): bin/paarth-omni's
# cmd_combo used to verify a repoint by calling ensure-ready.sh, which derives
# its "expected combo" from route-state.json — but route-state.json is only
# updated AFTER verification succeeds. That's circular: verifying a flip to
# "cheap" while route-state.json still says "dev" can never pass, so live
# repoints to a genuinely different route were silently impossible. Extracting
# the resolver logic here lets a caller verify against a combo id it already
# knows explicitly (the NEW target), independent of route-state.json.
#
# Replicates resolveComboForModel()'s own algorithm client-side (LLD §4
# amendment 3): enabled mappings only, priority descending, first glob match
# against the given pattern wins. On success echoes "<mapping_id> <combo_id>"
# (space-separated) and returns 0; returns 1 with no output if nothing
# resolves the pattern at all, or the mappings list couldn't be fetched/parsed.
omni_resolve_alias() {
  local base_url="$1" api_key="$2" pattern="$3"
  local mappings_json
  mappings_json="$(curl -sf -m 5 -H "Authorization: Bearer ${api_key}" "${base_url}/api/model-combo-mappings")" || return 1
  local winner
  winner="$(echo "$mappings_json" | jq -c '[ .[] | select(.enabled == true) ] | sort_by(-.priority)' 2>/dev/null)" || return 1
  local row row_pattern rid rcombo
  while IFS= read -r row; do
    row_pattern="$(echo "$row" | jq -r '.pattern' 2>/dev/null || echo '')"
    # shellcheck disable=SC2053
    if [[ "$pattern" == $row_pattern ]]; then
      rid="$(echo "$row" | jq -r '.id' 2>/dev/null || echo '')"
      rcombo="$(echo "$row" | jq -r '.comboId' 2>/dev/null || echo '')"
      echo "$rid $rcombo"
      return 0
    fi
  done < <(echo "$winner" | jq -c '.[]' 2>/dev/null || true)
  return 1
}

# ── json helpers (jq required; fail loudly if missing rather than guess) ───
omni_require_jq() {
  command -v jq >/dev/null 2>&1 || { omni_err "jq is required for OmniRoute adapter scripts"; exit 1; }
}

omni_config_get() {
  omni_require_jq
  jq -r "$1 // empty" "$OMNI_CONFIG" 2>/dev/null
}

# Reachability before scoped API keys exist. With REQUIRE_API_KEY=true the
# pinned gateway intentionally returns HTTP 401 + AUTH_001 from an unauthenticated
# /api/health request. That is positive evidence that the process is reachable
# and enforcing auth, not a restart signal. A bare 500 or malformed response is
# still unhealthy. Authenticated readiness is checked separately by
# ensure-ready.sh and must succeed normally.
omni_gateway_reachable() {
  local base_url="$1" timeout="${2:-5}" body=""
  body="$(curl -sS --connect-timeout "$timeout" --max-time "$timeout" \
    "${base_url}/api/health" 2>/dev/null)" || return 1
  printf '%s' "$body" | jq -e \
    '(.status == "ok") or (.error.code == "AUTH_001")' >/dev/null 2>&1
}

# Execute the pinned OmniRoute entrypoint with the exact Node runtime recorded
# by install.sh. This avoids `/usr/bin/env node` silently selecting an older NVM
# runtime when supervisors or hooks inherit a different PATH later.
omni_cli() {
  local node_bin="" omni_bin="" runtime_path="" host="127.0.0.1" port="20128" base_url=""
  if [[ -f "$OMNI_CONFIG" ]]; then
    node_bin="$(jq -r '.node_binary // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
    omni_bin="$(jq -r '.omniroute_binary // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
    runtime_path="$(jq -r '.runtime_path // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
    host="$(jq -r '.security_overrides.HOST // "127.0.0.1"' "$OMNI_CONFIG" 2>/dev/null || echo 127.0.0.1)"
    port="$(jq -r '.port // 20128' "$OMNI_CONFIG" 2>/dev/null || echo 20128)"
  fi
  base_url="http://${host}:${port}"
  if [[ -x "$node_bin" && ( -f "$omni_bin" || -x "$omni_bin" ) ]]; then
    env PATH="${runtime_path:-$(dirname "$node_bin"):/usr/local/bin:/usr/bin:/bin}" \
      OMNIROUTE_BASE_URL="$base_url" \
      "$node_bin" "$omni_bin" "$@"
    return
  fi
  OMNIROUTE_BASE_URL="$base_url" command omniroute "$@"
}
