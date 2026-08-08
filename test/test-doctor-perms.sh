#!/usr/bin/env bash
# test/test-doctor-perms.sh — paarth-doctor audits ~/.paarth permissions
# (dirs 0700, files 0600), repairs with --fix-perms, and keeps --json a single
# valid document for existing consumers.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCTOR="$SCRIPT_DIR/../bin/paarth-doctor"

TMPSTATE=$(mktemp -d)
trap 'rm -rf "$TMPSTATE"' EXIT
STATE="$TMPSTATE/.paarth"
ROOT="$TMPSTATE/install-root"
mkdir -p "$STATE/cost" "$STATE/brain" "$ROOT"
echo '{"daily_usd":20}' > "$STATE/cost/budget.json"
echo '{}' > "$STATE/brain/routes.jsonl"

fail() { echo "FAIL: $*"; exit 1; }

# paarth-doctor ORs two verdicts into one exit code: install drift AND state
# permissions. Adopt a throwaway install root so the install half is a
# deterministic 0 and the exit code reflects only the half this test controls.
# Without this the suite passes on a dev box that happens to have a healthy
# install and fails on every fresh CI checkout.
python3 "$SCRIPT_DIR/../bin/paarth-install-state" adopt --root "$ROOT" >/dev/null 2>&1 \
  || fail "could not adopt a throwaway install root"

doctor() { PAARTH_STATE_DIR="$STATE" "$DOCTOR" --root "$ROOT" "$@"; }

# `stat -f` is "file mode" on BSD but "file-system status" on GNU coreutils, where
# it partially succeeds — printing a filesystem dump to stdout AND exiting non-zero,
# so a `-f`-first fallback concatenates garbage onto the mode. GNU first is safe:
# BSD's `stat -c` exits non-zero with empty stdout.
mode_of() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }

# Deliberately loosen permissions the way real drift looks.
chmod 755 "$STATE" "$STATE/cost" "$STATE/brain"
chmod 644 "$STATE/cost/budget.json" "$STATE/brain/routes.jsonl"

# ── 1. Drift is detected and is a non-zero exit (so CI can gate on it) ──────
set +e
OUT=$(doctor 2>&1); RC=$?
set -e
[[ "$RC" -ne 0 ]] || fail "drifted state must exit non-zero, got $RC"
grep -q 'state hygiene' <<<"$OUT" || fail "no state hygiene section in output"
grep -q '0o755 (want 0o700)' <<<"$OUT" || fail "loose dir not reported"
grep -q '0o644 (want 0o600)' <<<"$OUT" || fail "loose file not reported"

# ── 2. Read-only by default — the audit must not have changed anything ─────
MODE=$(mode_of "$STATE/cost")
[[ "$MODE" == "755" ]] || fail "audit without --fix-perms modified permissions ($MODE)"

# ── 3. --fix-perms repairs, and a repaired tree exits zero ─────────────────
set +e
OUT=$(doctor --fix-perms 2>&1); RC=$?
set -e
[[ "$RC" -eq 0 ]] || fail "--fix-perms should exit 0 after repairing, got $RC"
grep -q 'repaired' <<<"$OUT" || fail "--fix-perms did not report repairs"

for d in "$STATE" "$STATE/cost" "$STATE/brain"; do
  MODE=$(mode_of "$d")
  [[ "$MODE" == "700" ]] || fail "dir $d is $MODE, want 700"
done
for f in "$STATE/cost/budget.json" "$STATE/brain/routes.jsonl"; do
  MODE=$(mode_of "$f")
  [[ "$MODE" == "600" ]] || fail "file $f is $MODE, want 600"
done

# ── 4. Idempotent — a second run reports clean and stays zero ──────────────
set +e
OUT=$(doctor 2>&1); RC=$?
set -e
[[ "$RC" -eq 0 ]] || fail "clean state must exit 0, got $RC"
grep -q 'permissions clean' <<<"$OUT" || fail "clean state not reported as clean"

# ── 5. --json stays ONE valid document carrying both checks ────────────────
JOUT=$(doctor --json 2>/dev/null)
echo "$JOUT" | jq -e . >/dev/null || fail "--json is not a single valid JSON document"
jq -e 'has("counts")' <<<"$JOUT" >/dev/null \
  || fail "--json lost the install-state 'counts' key consumers rely on"
jq -e '.state_permissions.drifted_count == 0' <<<"$JOUT" >/dev/null \
  || fail "--json state_permissions.drifted_count should be 0 on a clean tree"

# ── 6. Missing state dir is not an error ───────────────────────────────────
rm -rf "$STATE"
set +e
OUT=$(doctor 2>&1); RC=$?
set -e
[[ "$RC" -eq 0 ]] || fail "absent state dir must not fail the doctor, got $RC"
grep -q 'does not exist' <<<"$OUT" || fail "absent state dir not reported"

echo "test-doctor-perms: PASS"
