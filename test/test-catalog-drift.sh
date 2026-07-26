#!/usr/bin/env bash
# test/test-catalog-drift.sh — README.md's stated skill/agent counts must
# match what's actually on disk. Run `bin/paarth-catalog --write` to fix drift.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CATALOG="$ROOT/bin/paarth-catalog"

pass=0
fail=0

if [[ -x "$CATALOG" ]]; then
  echo "  PASS  bin/paarth-catalog is executable"
  pass=$((pass + 1))
else
  echo "  FAIL  bin/paarth-catalog missing or not executable"
  fail=$((fail + 1))
fi

echo ""
if "$CATALOG" --check; then
  echo "  PASS  bin/paarth-catalog --check exits 0 (README matches disk)"
  pass=$((pass + 1))
else
  echo "  FAIL  bin/paarth-catalog --check found drift — run 'bin/paarth-catalog --write'"
  fail=$((fail + 1))
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Tests: $((pass + fail))   PASS: $pass   FAIL: $fail"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

[[ $fail -eq 0 ]]
