#!/usr/bin/env bash
# test/test-unicode-safety.sh — scan skills/**/*.md and agents/*.md for
# zero-width characters and Latin/Cyrillic homoglyphs (both are classic
# prompt-injection / supply-chain smuggling techniques). Repo is clean as
# of Phase 1; this test enforces it stays that way.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

pass=0
fail=0

out=$(python3 - "$ROOT" <<'PY'
import glob
import os
import sys

root = sys.argv[1]
os.chdir(root)

ZERO_WIDTH = {
    "​": "ZERO WIDTH SPACE",
    "‌": "ZERO WIDTH NON-JOINER",
    "‍": "ZERO WIDTH JOINER",
    "﻿": "ZERO WIDTH NO-BREAK SPACE / BOM",
}

# Cyrillic letters commonly used to spoof Latin look-alikes.
HOMOGLYPHS = {
    "а": "CYRILLIC SMALL LETTER A",
    "е": "CYRILLIC SMALL LETTER IE",
    "о": "CYRILLIC SMALL LETTER O",
    "р": "CYRILLIC SMALL LETTER ER",
    "с": "CYRILLIC SMALL LETTER ES",
    "і": "CYRILLIC SMALL LETTER BYELORUSSIAN-UKRAINIAN I",
    "ѕ": "CYRILLIC SMALL LETTER DZE",
    "у": "CYRILLIC SMALL LETTER U",
    "ѕ".upper(): "CYRILLIC CAPITAL LETTER DZE",
}

files = sorted(set(glob.glob("skills/**/*.md", recursive=True) + glob.glob("agents/*.md")))
violations = []
for f in files:
    try:
        text = open(f, encoding="utf-8").read()
    except UnicodeDecodeError as e:
        violations.append((f, "decode-error", str(e)))
        continue
    for i, ch in enumerate(text):
        if ch in ZERO_WIDTH:
            violations.append((f, "zero-width", f"U+{ord(ch):04X} {ZERO_WIDTH[ch]} at offset {i}"))
        elif ch in HOMOGLYPHS:
            violations.append((f, "homoglyph", f"U+{ord(ch):04X} {HOMOGLYPHS[ch]} at offset {i}"))

print(f"SCANNED {len(files)}")
for f, kind, detail in violations:
    print(f"VIOLATION\t{f}\t{kind}\t{detail}")
PY
)

scanned_line=$(echo "$out" | grep -m1 '^SCANNED' || true)
violations=$(echo "$out" | grep '^VIOLATION' || true)

echo "  $scanned_line"

if [[ -z "$violations" ]]; then
  echo "  PASS  no zero-width chars or homoglyphs found"
  pass=$((pass + 1))
else
  echo "  FAIL  unicode-safety violations found:"
  while IFS=$'\t' read -r _ f kind detail; do
    echo "          $f  [$kind]  $detail"
  done <<< "$violations"
  fail=$((fail + 1))
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Tests: $((pass + fail))   PASS: $pass   FAIL: $fail"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

[[ $fail -eq 0 ]]
