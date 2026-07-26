#!/usr/bin/env bash
# test/test-personal-paths.sh — no personal filesystem paths leak into shipped
# surfaces (skills/, bin/, hooks/, agents/, rules/). docs/ and plan documents
# are allowed to mention them for context; those are excluded.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LEAK_PATTERN="/Users/animeshbasak"

pass=0
fail=0

SCAN_DIRS=()
for d in skills bin hooks agents rules; do
  [[ -d "$ROOT/$d" ]] && SCAN_DIRS+=("$ROOT/$d")
done

if [[ ${#SCAN_DIRS[@]} -eq 0 ]]; then
  echo "  FAIL  none of skills/, bin/, hooks/, agents/, rules/ exist under $ROOT"
  fail=$((fail + 1))
else
  hits=$(grep -rIl \
    --exclude-dir=.venv \
    --exclude-dir=node_modules \
    --exclude-dir=__pycache__ \
    --exclude-dir=.git \
    --exclude="*.pyc" \
    -e "$LEAK_PATTERN" \
    "${SCAN_DIRS[@]}" 2>/dev/null || true)

  if [[ -z "$hits" ]]; then
    echo "  PASS  no '$LEAK_PATTERN' found in: skills/ bin/ hooks/ agents/ rules/"
    pass=$((pass + 1))
  else
    echo "  FAIL  personal path '$LEAK_PATTERN' found in:"
    while IFS= read -r f; do
      echo "          ${f#$ROOT/}"
    done <<< "$hits"
    fail=$((fail + 1))
  fi
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Tests: $((pass + fail))   PASS: $pass   FAIL: $fail"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

[[ $fail -eq 0 ]]
