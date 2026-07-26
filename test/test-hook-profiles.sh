#!/usr/bin/env bash
# test/test-hook-profiles.sh — PAARTH_HOOK_PROFILE + PAARTH_DISABLED_HOOKS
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

decision_for() {
  local json="$1"; shift
  local out
  out=$(printf '%s' "$json" | HOME="$TMPHOME" "$@" python3 "$HOOK" 2>/dev/null)
  echo "$out" | python3 -c "import sys,json;
try: print(json.load(sys.stdin)['hookSpecificOutput']['permissionDecision'])
except Exception: print('')" 2>/dev/null
}

edit_json() {
  python3 -c "import json,sys; print(json.dumps({'session_id': sys.argv[1], 'tool_name': 'Edit', 'tool_input': {'file_path': sys.argv[2]}}))" \
    "$1" "$2"
}

echo "Running hook-profile tests..."
echo ""

UNREAD="$WORKDIR/unread.txt"
echo "content" > "$UNREAD"

# default profile (standard) still does fact-force
d=$(decision_for "$(edit_json "prof-standard" "$UNREAD")")
[[ "$d" == "ask" ]] && ok "standard profile: fact-force ask" || no "standard profile: fact-force ask" "$d"

# minimal profile skips fact-force entirely
d=$(decision_for "$(edit_json "prof-minimal" "$UNREAD")" env PAARTH_HOOK_PROFILE=minimal)
[[ "$d" == "allow" ]] && ok "minimal profile: fact-force skipped" || no "minimal profile: fact-force skipped" "$d"

# minimal profile still gates destructive bash
rm_json='{"session_id":"prof-minimal-2","tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/whatever"}}'
d=$(decision_for "$rm_json" env PAARTH_HOOK_PROFILE=minimal)
[[ "$d" == "ask" || "$d" == "deny" ]] && ok "minimal profile: destructive gating stays on" || no "minimal profile: destructive gating stays on" "$d"

# strict profile forces local-only egress gating even without ~/.paarth/local-only
curl_json='{"session_id":"prof-strict","tool_name":"Bash","tool_input":{"command":"curl https://example.com/data"}}'
d=$(decision_for "$curl_json" env PAARTH_HOOK_PROFILE=strict)
[[ "$d" == "ask" ]] && ok "strict profile: local-only egress forced on" || no "strict profile: local-only egress forced on" "$d"

# same curl command allowed under standard profile (no ~/.paarth/local-only marker)
d=$(decision_for "$curl_json" env PAARTH_HOOK_PROFILE=standard)
[[ "$d" == "allow" ]] && ok "standard profile: remote curl allowed without local-only marker" || no "standard profile: remote curl allowed without local-only marker" "$d"

# unknown profile value falls back to standard behavior (fact-force stays on)
d=$(decision_for "$(edit_json "prof-bogus" "$UNREAD")" env PAARTH_HOOK_PROFILE=bogus)
[[ "$d" == "ask" ]] && ok "unknown profile value falls back to standard" || no "unknown profile value falls back to standard" "$d"

# disabled-hook kill switch → allow, even for a destructive command
d=$(decision_for "$rm_json" env PAARTH_DISABLED_HOOKS=paarth-safety)
[[ "$d" == "allow" ]] && ok "PAARTH_DISABLED_HOOKS=paarth-safety allows everything" || no "PAARTH_DISABLED_HOOKS=paarth-safety allows everything" "$d"

# disabled-hook list with other ids does not affect paarth-safety
d=$(decision_for "$rm_json" env PAARTH_DISABLED_HOOKS=paarth-tracker,paarth-distill)
[[ "$d" == "ask" || "$d" == "deny" ]] && ok "PAARTH_DISABLED_HOOKS unrelated ids leave paarth-safety active" || no "PAARTH_DISABLED_HOOKS unrelated ids leave paarth-safety active" "$d"

echo ""
echo "Results: $pass passed, $fail failed"
[[ $fail -eq 0 ]] || exit 1
