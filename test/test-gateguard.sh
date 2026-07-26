#!/usr/bin/env bash
# test/test-gateguard.sh — GateGuard fact-force gate in paarth-safety.py
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/../hooks/paarth-safety.py"

TMPHOME=$(mktemp -d)
WORKDIR=$(mktemp -d)
trap 'rm -rf "$TMPHOME" "$WORKDIR"' EXIT
mkdir -p "$TMPHOME/.paarth"

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
no()  { echo "  FAIL  $1"; echo "        $2"; fail=$((fail + 1)); }

# decision_for <json> [env...] → prints permissionDecision (or "" on parse error)
decision_for() {
  local json="$1"; shift
  local out
  out=$(printf '%s' "$json" | HOME="$TMPHOME" "$@" python3 "$HOOK" 2>/dev/null)
  echo "$out" | python3 -c "import sys,json;
try: print(json.load(sys.stdin)['hookSpecificOutput']['permissionDecision'])
except Exception: print('')" 2>/dev/null
}

edit_json() {
  python3 -c "import json,sys; print(json.dumps({'session_id': sys.argv[1], 'tool_name': sys.argv[2], 'tool_input': {'file_path': sys.argv[3]}}))" \
    "$1" "$2" "$3"
}

echo "Running GateGuard tests..."
echo ""

EXISTING="$WORKDIR/existing.txt"
echo "hello" > "$EXISTING"
SESSION="gg-test-session"

# (a) edit to an unread existing file → expect ask
d=$(decision_for "$(edit_json "$SESSION" Edit "$EXISTING")")
[[ "$d" == "ask" ]] && ok "unread existing file: Edit asks" || no "unread existing file: Edit asks" "$d"

# (b) same file after a Read is recorded → expect allow
read_json=$(python3 -c "import json,sys; print(json.dumps({'session_id': sys.argv[1], 'tool_name': 'Read', 'tool_input': {'file_path': sys.argv[2]}}))" "$SESSION" "$EXISTING")
printf '%s' "$read_json" | HOME="$TMPHOME" python3 "$HOOK" >/dev/null 2>&1
d=$(decision_for "$(edit_json "$SESSION" Edit "$EXISTING")")
[[ "$d" == "allow" ]] && ok "read-then-edit: allowed" || no "read-then-edit: allowed" "$d"

# (c) PAARTH_GATEGUARD=off → expect allow even without a prior Read
UNREAD2="$WORKDIR/unread2.txt"
echo "hi" > "$UNREAD2"
d=$(decision_for "$(edit_json "gg-off-session" Edit "$UNREAD2")" env PAARTH_GATEGUARD=off)
[[ "$d" == "allow" ]] && ok "PAARTH_GATEGUARD=off bypasses fact-force" || no "PAARTH_GATEGUARD=off bypasses fact-force" "$d"

# destructive gating must stay ON when gateguard is off
rm_json='{"session_id":"gg-off-session","tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/whatever"}}'
d=$(decision_for "$rm_json" env PAARTH_GATEGUARD=off)
[[ "$d" == "ask" || "$d" == "deny" ]] && ok "PAARTH_GATEGUARD=off keeps destructive gating" || no "PAARTH_GATEGUARD=off keeps destructive gating" "$d"

# (d) rm -rf still asks/denies as before, with gateguard on
d=$(decision_for "$rm_json")
[[ "$d" == "ask" || "$d" == "deny" ]] && ok "rm -rf still gated" || no "rm -rf still gated" "$d"

# new-file creation via Write is never gated
NEWFILE="$WORKDIR/brand-new.txt"
d=$(decision_for "$(edit_json "gg-new-session" Write "$NEWFILE")")
[[ "$d" == "allow" ]] && ok "Write to nonexistent path is not gated" || no "Write to nonexistent path is not gated" "$d"

# Write to an EXISTING unread file is still gated
d=$(decision_for "$(edit_json "gg-write-existing" Write "$EXISTING")")
[[ "$d" == "ask" ]] && ok "Write to existing unread file asks" || no "Write to existing unread file asks" "$d"

echo ""
echo "Results: $pass passed, $fail failed"
[[ $fail -eq 0 ]] || exit 1
