#!/usr/bin/env bash
# test/test-validate-skills.sh — every skill/agent frontmatter + hooks.json validates
# against schemas/*.schema.json via bin/paarth-validate.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VALIDATE="$ROOT/bin/paarth-validate"

pass=0
fail=0

if [[ -x "$VALIDATE" ]]; then
  echo "  PASS  bin/paarth-validate is executable"
  pass=$((pass + 1))
else
  echo "  FAIL  bin/paarth-validate missing or not executable"
  fail=$((fail + 1))
fi

echo ""
if "$VALIDATE"; then
  echo "  PASS  bin/paarth-validate exits 0 (all skills/agents/hooks valid)"
  pass=$((pass + 1))
else
  echo "  FAIL  bin/paarth-validate exited non-zero — see output above"
  fail=$((fail + 1))
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Tests: $((pass + fail))   PASS: $pass   FAIL: $fail"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

[[ $fail -eq 0 ]]
