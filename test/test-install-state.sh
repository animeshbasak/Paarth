#!/usr/bin/env bash
# test/test-install-state.sh — end-to-end for the manifest-driven install-state layer.
#
# Builds a synthetic install into a TEMP root (never touches ~/.claude), then exercises
# adopt -> doctor(green) -> mutate -> doctor(flags) -> repair -> doctor(green) for both
# copy-files (hooks) and symlinked skills.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOL="$REPO/bin/paarth-install-state"

pass=0; fail=0
ok()   { echo "  PASS  $1"; pass=$((pass+1)); }
no()   { echo "  FAIL  $1"; fail=$((fail+1)); }

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT

# ── Build a synthetic install from the repo (mimic install.sh: copy hooks, link skills) ──
# hooks -> copied into root
for f in "$REPO"/hooks/paarth-*.py "$REPO"/hooks/paarth-*.sh; do
  [ -e "$f" ] && cp "$f" "$ROOT/$(basename "$f")"
done
# skills -> symlinked into root/skills (like the real installer)
mkdir -p "$ROOT/skills"
while IFS= read -r d; do
  name="$(basename "$d")"
  [ -f "$d/SKILL.md" ] && ln -sfn "$d" "$ROOT/skills/$name"
done < <(find "$REPO/skills" -mindepth 1 -maxdepth 1 -type d)
# agents -> copied
mkdir -p "$ROOT/agents"
for f in "$REPO"/agents/*.md; do cp "$f" "$ROOT/agents/$(basename "$f")"; done

# ── 1. adopt ──────────────────────────────────────────────────────────────────
if python3 "$TOOL" adopt --root "$ROOT" --repo "$REPO" >/dev/null; then
  ok "adopt succeeds"
else
  no "adopt succeeds"
fi
[ -f "$ROOT/paarth-install-state.json" ] && ok "state file written" || no "state file written"

# ── 2. doctor green on a fresh adopt ──────────────────────────────────────────
if python3 "$TOOL" doctor --root "$ROOT" --repo "$REPO" >/dev/null; then
  ok "doctor clean after adopt (exit 0)"
else
  no "doctor clean after adopt (exit 0)"
fi

# ── 3. mutate a copied hook -> doctor must flag MODIFIED ───────────────────────
HOOK="$ROOT/paarth-safety.py"
echo "# tampered $(date +%s)" >> "$HOOK"
if python3 "$TOOL" doctor --root "$ROOT" --repo "$REPO" >/dev/null; then
  no "doctor flags a modified hook (should exit 1)"
else
  ok "doctor flags a modified hook (exit 1)"
fi
# Capture first: doctor exits 1 on drift, which would poison a `| grep` under pipefail.
DJSON="$(python3 "$TOOL" doctor --root "$ROOT" --repo "$REPO" --json 2>/dev/null || true)"
echo "$DJSON" | grep -q MODIFIED \
  && ok "doctor reports MODIFIED status" || no "doctor reports MODIFIED status"

# ── 4. repair -> doctor green again ───────────────────────────────────────────
python3 "$TOOL" repair --root "$ROOT" --repo "$REPO" >/dev/null || true
if python3 "$TOOL" doctor --root "$ROOT" --repo "$REPO" >/dev/null; then
  ok "doctor clean after repair"
else
  no "doctor clean after repair"
fi

# ── 5. delete a hook -> doctor MISSING -> repair restores ─────────────────────
rm -f "$ROOT/paarth-distill.sh"
DJSON="$(python3 "$TOOL" doctor --root "$ROOT" --repo "$REPO" --json 2>/dev/null || true)"
echo "$DJSON" | grep -q MISSING \
  && ok "doctor reports MISSING for deleted file" || no "doctor reports MISSING for deleted file"
python3 "$TOOL" repair --root "$ROOT" --repo "$REPO" >/dev/null || true
[ -f "$ROOT/paarth-distill.sh" ] && ok "repair restores deleted file" || no "repair restores deleted file"

# ── 6. break a skill symlink -> doctor DRIFTED ────────────────────────────────
SKILL_LINK="$(find "$ROOT/skills" -maxdepth 1 -type l | head -1)"
if [ -n "$SKILL_LINK" ]; then
  rm "$SKILL_LINK"; mkdir -p "$SKILL_LINK"  # replace symlink with a real dir
  DJSON="$(python3 "$TOOL" doctor --root "$ROOT" --repo "$REPO" --json 2>/dev/null || true)"
  echo "$DJSON" | grep -q DRIFTED \
    && ok "doctor reports DRIFTED for replaced symlink" || no "doctor reports DRIFTED for replaced symlink"
else
  echo "  SKIP  no skill symlink present"
fi

# ── 7. dry-run repair does not write ──────────────────────────────────────────
rm -f "$ROOT/paarth-tracker.sh"
python3 "$TOOL" repair --root "$ROOT" --repo "$REPO" --dry-run >/dev/null
[ ! -f "$ROOT/paarth-tracker.sh" ] && ok "dry-run repair writes nothing" || no "dry-run repair writes nothing"

echo ""
echo "install-state: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
