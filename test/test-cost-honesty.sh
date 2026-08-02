#!/usr/bin/env bash
# test/test-cost-honesty.sh — every figure paarth-cost prints carries its provenance
# (measured / estimated / unavailable), and an unknown spend is never shown as $0.00.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COST_BIN="$SCRIPT_DIR/../bin/paarth-cost"

TMPHOME=$(mktemp -d)
trap 'rm -rf "$TMPHOME"' EXIT
mkdir -p "$TMPHOME/.paarth/cost"
NOW="$(date -u -Iseconds)"
CALLS="$TMPHOME/.paarth/cost/calls.jsonl"

fail() { echo "FAIL: $*"; exit 1; }
# `grep -q X && fail` would abort under `set -e` when the assertion PASSES
# (grep returns 1, and it is the last command of the AND-list). Use an explicit
# negated form so a passing assertion is silent and a failing one reports.
refute_grep() { # refute_grep <pattern> <text> <message>
  if grep -q "$1" <<<"$2"; then fail "$3"; fi
}

# ── 1. No cost file at all → unavailable, and never the string "$0.00" ──────
OUT=$(HOME="$TMPHOME" "$COST_BIN" today)
grep -q 'unavailable' <<<"$OUT" || fail "no-file: expected 'unavailable', got: $OUT"
refute_grep '\$0\.00' "$OUT" "no-file: rendered unknown spend as \$0.00"
JOUT=$(HOME="$TMPHOME" "$COST_BIN" today --json)
echo "$JOUT" | jq -e . >/dev/null || fail "no-file: invalid JSON"
[[ "$(jq -r '.total_usd_provenance' <<<"$JOUT")" == "unavailable" ]] \
  || fail "no-file: total_usd_provenance != unavailable"

# ── 2. File exists but no records in range → unavailable, not zero ──────────
: > "$CALLS"
OUT=$(HOME="$TMPHOME" "$COST_BIN" today)
grep -q 'unavailable' <<<"$OUT" || fail "empty-file: expected 'unavailable', got: $OUT"
refute_grep '\$0\.00' "$OUT" "empty-file: rendered unknown spend as \$0.00"
JOUT=$(HOME="$TMPHOME" "$COST_BIN" today --json)
[[ "$(jq -r '.total_usd_provenance' <<<"$JOUT")" == "unavailable" ]] \
  || fail "empty-file: total_usd_provenance != unavailable"

# ── 3. Pure v2 records on known tiers → measured ────────────────────────────
cat > "$CALLS" <<JSONL
{"ts":"$NOW","model":"claude-opus-5","input_tokens":1000,"output_tokens":2000,"cache_write_tokens":0,"cache_read_tokens":0}
JSONL
JOUT=$(HOME="$TMPHOME" "$COST_BIN" today --json)
[[ "$(jq -r '.total_usd_provenance' <<<"$JOUT")" == "measured" ]] \
  || fail "v2-known: expected measured, got $(jq -r '.total_usd_provenance' <<<"$JOUT")"
[[ "$(jq -r '.by_model.opus.provenance' <<<"$JOUT")" == "measured" ]] \
  || fail "v2-known: opus tier not measured"
if jq -e 'has("estimation_reasons")' <<<"$JOUT" >/dev/null; then
  fail "v2-known: estimation_reasons present on a fully measured result"
fi

# ── 4. v1 record → estimated, with the reason named ─────────────────────────
cat > "$CALLS" <<JSONL
{"ts":"$NOW","model":"claude-sonnet-5","tokens":40000}
JSONL
JOUT=$(HOME="$TMPHOME" "$COST_BIN" today --json)
[[ "$(jq -r '.total_usd_provenance' <<<"$JOUT")" == "estimated" ]] \
  || fail "v1-record: expected estimated"
jq -e '.estimation_reasons.sonnet[0] | test("output-only")' <<<"$JOUT" >/dev/null \
  || fail "v1-record: reason does not name the output-only approximation"
OUT=$(HOME="$TMPHOME" "$COST_BIN" today)
grep -q 'estimated' <<<"$OUT" || fail "v1-record: text output missing 'estimated'"

# ── 5. Unrecognized model → estimated (fallback rates are a guess) ──────────
cat > "$CALLS" <<JSONL
{"ts":"$NOW","model":"some-unlisted-model","input_tokens":10000,"output_tokens":5000,"cache_write_tokens":0,"cache_read_tokens":0}
JSONL
JOUT=$(HOME="$TMPHOME" "$COST_BIN" today --json)
[[ "$(jq -r '.by_model.unknown.provenance' <<<"$JOUT")" == "estimated" ]] \
  || fail "unknown-model: expected estimated"
jq -e '.estimation_reasons.unknown[0] | test("fallback rates")' <<<"$JOUT" >/dev/null \
  || fail "unknown-model: reason does not name the fallback rates"

# ── 6. Local models are genuinely free → measured, not estimated ────────────
cat > "$CALLS" <<JSONL
{"ts":"$NOW","model":"ollama/qwen3","input_tokens":90000,"output_tokens":9000,"cache_write_tokens":0,"cache_read_tokens":0}
JSONL
JOUT=$(HOME="$TMPHOME" "$COST_BIN" today --json)
[[ "$(jq -r '.by_model.local.provenance' <<<"$JOUT")" == "measured" ]] \
  || fail "local: a real \$0 price is measured, not estimated"

# ── 7. One estimated tier taints the total, others stay measured ────────────
cat > "$CALLS" <<JSONL
{"ts":"$NOW","model":"claude-opus-5","input_tokens":1000,"output_tokens":2000,"cache_write_tokens":0,"cache_read_tokens":0}
{"ts":"$NOW","model":"claude-sonnet-5","tokens":40000}
JSONL
JOUT=$(HOME="$TMPHOME" "$COST_BIN" today --json)
[[ "$(jq -r '.total_usd_provenance' <<<"$JOUT")" == "estimated" ]] \
  || fail "mixed: one estimated tier must make the total estimated"
[[ "$(jq -r '.by_model.opus.provenance' <<<"$JOUT")" == "measured" ]] \
  || fail "mixed: clean tier must stay measured"

# ── 8. Backcompat — existing consumer fields keep their names and types ─────
for f in total_usd pct_of_plan time_to_5h_reset_minutes recent_429_count_60s plan_limit_usd; do
  jq -e "has(\"$f\")" <<<"$JOUT" >/dev/null || fail "backcompat: missing field $f"
done
[[ "$(jq -r '.total_usd | type' <<<"$JOUT")" == "number" ]] \
  || fail "backcompat: total_usd must stay a number for paarth-cost-alerts / limit-watch"
[[ "$(jq -r '.pct_of_plan | type' <<<"$JOUT")" == "number" ]] \
  || fail "backcompat: pct_of_plan must stay a number"

echo "test-cost-honesty: PASS"
