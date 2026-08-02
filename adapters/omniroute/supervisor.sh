#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# PAARTH — OmniRoute supervisor
# Singleton ownership lease (I4) + GC loop (I5) + health/restart loop (I6).
# Started detached by `paarth-code` or `bin/paarth-omni up`; never started
# directly by a user. See architecture/LLD-omniroute.md.
#
# State-based, not tick-based (I6): every decision below is recomputed from
# stored timestamps on each iteration, so system sleep / wall-clock jumps
# self-correct on the next wake rather than drifting.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./lib.sh
source "$SCRIPT_DIR/lib.sh"
omni_require_jq

mkdir -p "$OMNI_SESSIONS_DIR"

POLL_SECONDS="$(omni_config_get '.supervisor.poll_seconds')"; POLL_SECONDS="${POLL_SECONDS:-15}"
MAX_RESTARTS_PER_HOUR="$(omni_config_get '.supervisor.max_restarts_per_hour')"; MAX_RESTARTS_PER_HOUR="${MAX_RESTARTS_PER_HOUR:-4}"
GRACE_SECONDS="$(omni_config_get '.supervisor.grace_seconds')"; GRACE_SECONDS="${GRACE_SECONDS:-120}"
PORT="$(omni_config_get '.port')"; PORT="${PORT:-20128}"
GATEWAY_HOST="$(omni_config_get '.security_overrides.HOST')"; GATEWAY_HOST="${GATEWAY_HOST:-127.0.0.1}"

RESTART_LOG="$OMNI_HOME/restart_log.jsonl"
EMPTY_SINCE_FILE="$OMNI_HOME/empty_registry_since"

# ── singleton ownership lease (I4) ──────────────────────────────────────────
# Held for this process's entire lifetime via fd 9 (kept open by not
# subshelling). If another supervisor already holds it, this is a "start-or-
# join" call from paarth-code — just exit 0, the existing supervisor is
# authoritative.
if ! omni_try_acquire_lease "$OMNI_SUPERVISOR_LOCK"; then
  omni_info "supervisor lease already held — joining existing supervisor, not starting a second one"
  exit 0
fi
# omni_try_acquire_lease already wrote our (pid, proc_start_time, boot_id) into
# $OMNI_SUPERVISOR_LOCK/{pid,start,boot} — that IS our identity record.
# SessionStart's local liveness check (LLD §3a) and `paarth-omni doctor` read
# it from there directly; no separate file to keep in sync.

cleanup() {
  omni_release_lease "$OMNI_SUPERVISOR_LOCK"
}
trap cleanup EXIT

# A prior clean self-stop may leave the last empty-registry timestamp behind.
# This process owns a newly-acquired lease, so it begins a new grace window;
# retaining the old timestamp would make an explicit restart immediately stop.
rm -f "$EMPTY_SINCE_FILE"

omni_log_event "$(jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg pid "$$" \
  '{type: "supervisor_started", ts: $ts, pid: ($pid|tonumber)}')"

# GC pass (I5) and live-session counting now live in lib.sh as
# omni_gc_sessions/omni_live_session_count — shared with bin/paarth-omni's
# status/down subcommands so the rules can't drift between the two.

# ── restart-cap sliding window (I6) ─────────────────────────────────────────
# RESTART_LOG holds one JSON line per restart attempt: {"ts": <epoch seconds>}.
# The window is recomputed from these stored timestamps every check — never
# from an in-memory counter — so it self-corrects across sleep/wake.
prune_and_count_restarts() {
  local now cutoff
  now="$(date -u +%s)"
  cutoff=$((now - 3600))
  if [[ -f "$RESTART_LOG" ]]; then
    jq -c --argjson cutoff "$cutoff" 'select(.ts >= $cutoff)' "$RESTART_LOG" > "${RESTART_LOG}.tmp" 2>/dev/null \
      && mv "${RESTART_LOG}.tmp" "$RESTART_LOG" || true
  fi
  [[ -f "$RESTART_LOG" ]] && wc -l < "$RESTART_LOG" | tr -d ' ' || echo 0
}

next_retry_at() {
  # Oldest timestamp in the current window + 3600s is when the window frees a slot.
  if [[ -f "$RESTART_LOG" && -s "$RESTART_LOG" ]]; then
    jq -s 'map(.ts) | min' "$RESTART_LOG" 2>/dev/null | awk '{print $1+3600}'
  else
    echo "null"
  fi
}

record_restart_attempt() {
  local now; now="$(date -u +%s)"
  jq -nc --argjson ts "$now" '{ts: $ts}' >> "$RESTART_LOG"
}

# ── gateway health/restart ──────────────────────────────────────────────────
gateway_healthy() {
  omni_gateway_reachable "http://${GATEWAY_HOST}:${PORT}" 5
}

gateway_listener_pids() {
  # A failed health response does not imply the port is free. OmniRoute can
  # leave its Next.js child listening while returning HTTP 500; starting a new
  # wrapper then creates an EADDRINUSE loop and consumes the restart budget.
  # lsof is available on the supported macOS runtime and commonly on Linux.
  # The ss fallback intentionally returns a non-PID sentinel: restart_gateway
  # only needs to know that a listener exists.
  if command -v lsof >/dev/null 2>&1; then
    lsof -tiTCP:"$PORT" -sTCP:LISTEN 2>/dev/null || true
  elif command -v ss >/dev/null 2>&1; then
    if ss -H -ltn "sport = :${PORT}" 2>/dev/null | grep -q .; then
      echo unknown
    fi
  fi
}

restart_gateway() {
  if [[ -f "$OMNI_SHUTDOWN_MARKER" ]] && ! omni_startup_intent_live; then
    omni_warn "shutdown marker present — not restarting gateway (run: paarth-omni up)"
    return 1
  fi
  local listener_pids listener_count
  listener_pids="$(gateway_listener_pids)"
  if [[ -n "$listener_pids" ]]; then
    listener_count="$(printf '%s\n' "$listener_pids" | grep -c . || true)"
    omni_warn "gateway health failed but port ${GATEWAY_HOST}:${PORT} already has ${listener_count} listener(s) — refusing duplicate restart"
    omni_log_event "$(jq -n \
      --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      --argjson port "$PORT" \
      --argjson listener_count "$listener_count" \
      '{type: "gateway_port_conflict", ts: $ts, port: $port, listener_count: $listener_count}')"
    return 1
  fi
  local in_window; in_window="$(prune_and_count_restarts)"
  if (( in_window >= MAX_RESTARTS_PER_HOUR )); then
    omni_warn "restart cap reached (${in_window}/${MAX_RESTARTS_PER_HOUR} in the last hour) — next_retry_at=$(next_retry_at)"
    omni_log_event "$(jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson n "$in_window" \
      '{type: "restart_capped", ts: $ts, restarts_in_window: $n}')"
    return 1
  fi
  # NOTE: the exact gateway start command is provisioned by install.sh into
  # config.json's `.gateway_start_cmd` once the CLI invocation is confirmed
  # against the installed package (kept out of this script so a wrong guess
  # here can't silently ship — see architecture/LLD-omniroute.md §4 note).
  local start_cmd work_dir
  start_cmd="$(omni_config_get '.gateway_start_cmd')"
  work_dir="$(omni_config_get '.gateway_work_dir')"
  if [[ -z "$start_cmd" ]]; then
    omni_err "gateway_start_cmd not set in config.json — run adapters/omniroute/install.sh first"
    return 1
  fi
  if [[ -z "$work_dir" || ! -d "$work_dir" ]]; then
    omni_err "gateway_work_dir is missing or not a directory — rerun adapters/omniroute/install.sh"
    return 1
  fi
  record_restart_attempt
  omni_info "restarting OmniRoute gateway on ${GATEWAY_HOST}:${PORT} (command and credentials redacted)"
  local early_recovery midstream_recovery
  early_recovery="$(omni_config_get '.combo_policy.STREAM_RECOVERY_ENABLED')"
  midstream_recovery="$(omni_config_get '.combo_policy.STREAM_RECOVERY_MIDSTREAM_ENABLED')"
  early_recovery="${early_recovery:-true}"
  midstream_recovery="${midstream_recovery:-false}"
  touch "$OMNI_HOME/gateway.log"
  chmod 600 "$OMNI_HOME/gateway.log"
  local previous_dir="$PWD" gateway_pid
  if ! cd "$work_dir"; then
    omni_err "cannot enter isolated gateway_work_dir: $work_dir"
    return 1
  fi
  # shellcheck disable=SC2086
  nohup env \
    STREAM_RECOVERY_ENABLED="$early_recovery" \
    STREAM_RECOVERY_MIDSTREAM_ENABLED="$midstream_recovery" \
    $start_cmd >>"$OMNI_HOME/gateway.log" 2>&1 &
  gateway_pid=$!
  cd "$previous_dir" || {
    omni_err "cannot restore supervisor working directory: $previous_dir"
    kill "$gateway_pid" 2>/dev/null || true
    return 1
  }
  echo "$gateway_pid" > "$OMNI_GATEWAY_PID"
  omni_log_event "$(jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg pid "$gateway_pid" \
    '{type: "gateway_restarted", ts: $ts, pid: ($pid|tonumber)}')"
}

# ── main loop ────────────────────────────────────────────────────────────────
omni_info "supervisor running (pid $$), polling every ${POLL_SECONDS}s"
while true; do
  omni_gc_sessions

  if ! gateway_healthy; then
    omni_warn "gateway unhealthy, attempting restart"
    restart_gateway || true
  fi

  count="$(omni_live_session_count)"
  if [[ "$count" -eq 0 ]]; then
    if [[ ! -f "$EMPTY_SINCE_FILE" ]]; then
      date -u +%s > "$EMPTY_SINCE_FILE"
    else
      since="$(cat "$EMPTY_SINCE_FILE")"
      now="$(date -u +%s)"
      if (( now - since >= GRACE_SECONDS )); then
        omni_info "no live sessions for ${GRACE_SECONDS}s — clean self-stop"
        omni_log_event "$(jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '{type: "supervisor_self_stopped", ts: $ts}')"
        exit 0
      fi
    fi
  else
    # A registration during grace cancels shutdown (I5).
    rm -f "$EMPTY_SINCE_FILE"
  fi

  sleep "$POLL_SECONDS"
done
