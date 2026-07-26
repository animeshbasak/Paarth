#!/usr/bin/env python3
# paarth-safety.py — PreToolUse reversibility-aware action gate
#
# Wired by install.sh into ~/.claude/settings.json under hooks.PreToolUse.
# Reads Claude Code hook JSON from stdin, emits a decision JSON to stdout.
#
# Decisions:
#   - allow: tool runs without prompting
#   - ask:   user is prompted to confirm
#   - deny:  tool is blocked, model is told why
#
# Pre-authorization sources (in order):
#   1. ~/.paarth/safety/allow.txt        — one regex per line
#   2. CLAUDE.md "## PAARTH Safety Allow" section bullets
#   3. settings.local.json permissions.allow (Claude already honors)
#
# Bypass: PAARTH_SAFETY=off in env disables the gate entirely.
#
# Local-only mode (~/.paarth/local-only present): network egress patterns
# (curl/wget to non-localhost) are also gated.
#
# GateGuard fact-force (Phase 4): the first Edit/Write/MultiEdit/NotebookEdit
# to an existing file this session that has not been Read (or grepped) first
# is answered with `ask` (not a hard deny) so it stays non-blocking. New-file
# creation via Write is never gated. Opt-out: PAARTH_GATEGUARD=off.
# Per-session read state lives at ~/.paarth/session/<session_id>/read-files.txt.
#
# Hook profiles: PAARTH_HOOK_PROFILE=minimal|standard|strict (default standard).
#   minimal  = destructive gating only, no fact-force
#   standard = destructive + fact-force ask
#   strict   = destructive + fact-force + local-only egress gating always on
# PAARTH_DISABLED_HOOKS=<comma-separated ids> — if "paarth-safety" is listed,
# this hook allows everything unconditionally (kill switch).

from __future__ import annotations

import datetime
import json
import os
import re
import sys
from pathlib import Path

HOOK_ID = "paarth-safety"
HOOK_PROFILES = ("minimal", "standard", "strict")

# Bash programs whose args are file reads — used for best-effort GateGuard
# read-tracking on the tool events paarth-safety actually receives (see
# PreToolUse matcher note in the module docstring above).
READ_BASH_CMDS = {
    "cat", "head", "tail", "less", "more", "bat",
    "sed", "awk", "grep", "rg", "fgrep", "egrep", "strings",
}

# ──────────────────────────────────────────────────────────────────────────────
# Risky patterns (regex, anchored loosely)
# ──────────────────────────────────────────────────────────────────────────────

RISKY_BASH = [
    # Destructive filesystem
    (r"\brm\s+(-[a-zA-Z]*r[a-zA-Z]*f|-[a-zA-Z]*f[a-zA-Z]*r)", "rm -rf"),
    (r"\bsudo\s+rm\b",                                          "sudo rm"),
    (r"^\s*:\(\)\s*\{\s*:\|:&\s*\}\s*;\s*:\s*$",                "fork bomb"),
    (r"\bchmod\s+-R\s+0?777\b",                                 "chmod -R 777"),
    (r"\bdd\s+if=.*\s+of=/dev/(sd[a-z]|disk[0-9]|nvme[0-9])",   "dd to raw disk"),
    (r">\s*/dev/(sd[a-z]|disk[0-9]|nvme[0-9])",                 "redirect to raw disk"),
    (r"\bmkfs\.[a-z0-9]+\b",                                    "mkfs"),

    # Git destructive
    (r"\bgit\s+push\s+(?:--force\b|--force[^=]|-f\b)",          "git push --force"),
    (r"\bgit\s+reset\s+--hard\b",                               "git reset --hard"),
    (r"\bgit\s+clean\s+-[a-zA-Z]*f",                            "git clean -f"),
    (r"\bgit\s+checkout\s+\.",                                  "git checkout ."),
    (r"\bgit\s+restore\s+\.",                                   "git restore ."),
    (r"\bgit\s+branch\s+-D\b",                                  "git branch -D"),
    (r"--no-verify\b",                                          "skipping git hooks (--no-verify)"),
    (r"\bgit\s+commit\s+--amend\b",                             "git commit --amend"),
    (r"\bgit\s+rebase\s+-i\b",                                  "interactive rebase"),

    # Database destructive
    (r"\bDROP\s+(TABLE|DATABASE|SCHEMA|INDEX|VIEW)\b",          "DROP statement"),
    (r"\bTRUNCATE\s+TABLE\b",                                   "TRUNCATE"),
    (r"\bDELETE\s+FROM\s+\w+(?!\s+WHERE\b)",                    "unbounded DELETE FROM"),
    (r"\bUPDATE\s+\w+\s+SET\b(?![^;]*\bWHERE\b)",               "unbounded UPDATE"),

    # Migrations / package downgrades
    (r"\bmigrate\s+down\b",                                     "migrate down"),
    (r"\bmigration:rollback\b",                                 "migration rollback"),
    (r"\bnpm\s+uninstall\b",                                    "npm uninstall"),
    (r"\bpip\s+uninstall\b",                                    "pip uninstall"),

    # Process / network mass-kill
    (r"\bkill(all)?\s+-9\s+",                                   "kill -9"),
    (r"\bpkill\s+-9\b",                                         "pkill -9"),

    # Permission-skip / sandbox-escape (these should never be issued by Claude)
    (r"--dangerously-skip-permissions",                         "--dangerously-skip-permissions"),
]

RISKY_NETWORK = [
    (r"\bcurl\b[^|]*\bhttps?://(?!(?:localhost|127\.0\.0\.1|0\.0\.0\.0|::1))",  "curl to remote host"),
    (r"\bwget\b[^|]*\bhttps?://(?!(?:localhost|127\.0\.0\.1|0\.0\.0\.0|::1))",  "wget remote"),
]

# Organisation-wide model restriction: where a Bash command selects a model,
# capture the model token so we can check it against the org policy's
# allowed_model_tiers (see bin/paarth-org-policy).
MODEL_SELECTORS = [
    re.compile(r"--model[=\s]+([\w./:-]+)", re.I),
    re.compile(r"\b(?:ANTHROPIC|PAARTH|CLAUDE)_MODEL=([\w./:-]+)", re.I),
    re.compile(r"\bpaarth-switch\s+to\s+([\w./:-]+)", re.I),
]
_LOCAL_MARKERS = ("local", "ollama", "llamacpp", "lmstudio", "qwen", "deepseek", "minimax")

# Edit/Write tools — block edits to sensitive files unless pre-approved
SENSITIVE_PATHS = [
    re.compile(r"(^|/)\.env(\.|$)"),
    re.compile(r"/\.aws/credentials$"),
    re.compile(r"/\.ssh/id_(rsa|ed25519|dsa|ecdsa)$"),
    re.compile(r"/id_(rsa|ed25519|dsa|ecdsa)\.pub$"),
    re.compile(r"\.pem$"),
    re.compile(r"\.key$"),
    re.compile(r"^/etc/"),
    re.compile(r"^/System/"),
    re.compile(r"\.netrc$"),
]


# ──────────────────────────────────────────────────────────────────────────────
# Pre-authorization
# ──────────────────────────────────────────────────────────────────────────────

def load_allow_patterns() -> list[re.Pattern]:
    home = Path.home()
    sources = [
        home / ".paarth" / "safety" / "allow.txt",
        home / ".claude" / "CLAUDE.md",
    ]
    patterns: list[re.Pattern] = []
    for src in sources:
        if not src.exists():
            continue
        try:
            text = src.read_text(encoding="utf-8", errors="ignore")
        except Exception:
            continue
        if src.name == "CLAUDE.md":
            # Extract bullets under "## PAARTH Safety Allow" through next heading
            m = re.search(
                r"^##+\s*PAARTH\s+Safety\s+Allow\s*$(.*?)(?=^##+\s|\Z)",
                text, flags=re.M | re.S | re.I,
            )
            if not m:
                continue
            block = m.group(1)
            for line in block.splitlines():
                line = line.strip()
                if line.startswith("- ") or line.startswith("* "):
                    pat = line[2:].strip().strip("`")
                    if pat:
                        try:
                            patterns.append(re.compile(pat))
                        except re.error:
                            pass
        else:
            for line in text.splitlines():
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                try:
                    patterns.append(re.compile(line))
                except re.error:
                    pass
    return patterns


def is_pre_approved(payload: str, allowed: list[re.Pattern]) -> bool:
    return any(p.search(payload) for p in allowed)


# ──────────────────────────────────────────────────────────────────────────────
# Classification
# ──────────────────────────────────────────────────────────────────────────────

def _tier_of(model: str) -> str:
    m = (model or "").lower()
    if any(marker in m for marker in _LOCAL_MARKERS):
        return "local"
    for k in ("opus", "sonnet", "haiku"):
        if k in m:
            return k
    return "unknown"


def load_org_policy() -> dict:
    """Read ~/.paarth/org-policy.json (mirrors bin/paarth-org-policy)."""
    try:
        with open(Path.home() / ".paarth" / "org-policy.json") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def classify_model_policy(command: str) -> str | None:
    """Return a label when the command selects a model tier the organisation
    policy disallows. None when there is no restriction or no model selected."""
    if os.environ.get("PAARTH_ORG_POLICY") == "off":
        return None
    allowed = load_org_policy().get("allowed_model_tiers")
    if not allowed:
        return None
    for selector in MODEL_SELECTORS:
        for token in selector.findall(command):
            tier = _tier_of(token)
            if tier not in allowed:
                return f"off-policy model '{token}' (tier {tier}; org allows {', '.join(allowed)})"
    return None


def classify_bash(command: str) -> tuple[str | None, str | None]:
    for pattern, label in RISKY_BASH:
        if re.search(pattern, command, flags=re.I):
            return label, "risky"
    label = classify_model_policy(command)
    if label:
        return label, "org-policy"
    if local_only_forced() or (Path.home() / ".paarth" / "local-only").exists():
        for pattern, label in RISKY_NETWORK:
            if re.search(pattern, command, flags=re.I):
                return label, "network"
    return None, None


def classify_path(path: str) -> str | None:
    if not path:
        return None
    for pat in SENSITIVE_PATHS:
        if pat.search(path):
            return f"sensitive path ({path})"
    return None


# ──────────────────────────────────────────────────────────────────────────────
# Hook profiles + per-hook kill switch
# ──────────────────────────────────────────────────────────────────────────────

def disabled_hooks() -> set[str]:
    raw = os.environ.get("PAARTH_DISABLED_HOOKS", "")
    return {h.strip() for h in raw.split(",") if h.strip()}


def active_profile() -> str:
    raw = (os.environ.get("PAARTH_HOOK_PROFILE") or "standard").strip().lower()
    return raw if raw in HOOK_PROFILES else "standard"


def gateguard_enabled() -> bool:
    if os.environ.get("PAARTH_GATEGUARD") == "off":
        return False
    return active_profile() in ("standard", "strict")


def local_only_forced() -> bool:
    return active_profile() == "strict"


# ──────────────────────────────────────────────────────────────────────────────
# GateGuard fact-force: per-session read tracking
# ──────────────────────────────────────────────────────────────────────────────

def _norm_path(path: str) -> str:
    try:
        return str(Path(path).expanduser().resolve())
    except Exception:
        return path


def session_id_of(payload: dict) -> str:
    for key in ("session_id", "sessionId"):
        value = payload.get(key)
        if value:
            return re.sub(r"[^A-Za-z0-9_.-]", "_", str(value))[:128]
    return "day-" + datetime.date.today().isoformat()


def _read_files_path(session_id: str) -> Path:
    return Path.home() / ".paarth" / "session" / session_id / "read-files.txt"


def record_read(session_id: str, path: str) -> None:
    """Best-effort. Never raises — a tracking failure must not block a tool."""
    if not path:
        return
    try:
        state = _read_files_path(session_id)
        state.parent.mkdir(parents=True, exist_ok=True)
        with open(state, "a", encoding="utf-8") as f:
            f.write(_norm_path(path) + "\n")
    except Exception:
        pass


def has_been_read(session_id: str, path: str) -> bool:
    try:
        state = _read_files_path(session_id)
        if not state.exists():
            return False
        target = _norm_path(path)
        with open(state, encoding="utf-8", errors="ignore") as f:
            for line in f:
                if line.strip() == target:
                    return True
    except Exception:
        pass
    return False


def record_bash_reads(session_id: str, command: str) -> None:
    """Best-effort tracking of files read via Bash (cat/grep/sed/...), since
    the PreToolUse matcher that wires paarth-safety.py does not include the
    native Read/Grep/Glob tools (see module docstring)."""
    try:
        for segment in re.split(r"&&|\|\||[;|]", command or ""):
            tokens = segment.strip().split()
            if not tokens:
                continue
            prog = os.path.basename(tokens[0])
            if prog not in READ_BASH_CMDS:
                continue
            for tok in tokens[1:]:
                if tok.startswith("-"):
                    continue
                if "/" in tok or re.match(r"^[\w.-]+\.[\w-]+$", tok):
                    record_read(session_id, tok)
    except Exception:
        pass


def gateguard_reason(session_id: str, tool_name: str, path: str) -> str | None:
    if not path or not gateguard_enabled():
        return None
    try:
        exists = Path(path).expanduser().exists()
    except Exception:
        exists = True  # fail open on stat errors — don't gate on uncertainty
    if tool_name == "Write" and not exists:
        return None  # new-file creation is never gated
    if has_been_read(session_id, path):
        return None
    return (
        f"paarth-safety (gateguard): {path} has not been read this session — "
        f"Read {path} (and its importers for interface files) before editing — "
        f"investigate before mutating."
    )


# ──────────────────────────────────────────────────────────────────────────────
# Hook entrypoint
# ──────────────────────────────────────────────────────────────────────────────

def emit(decision: str, reason: str = "", *, exit_code: int = 0) -> None:
    """Emit Claude Code hook response and exit.

    Claude Code understands either a JSON object on stdout with
    `permissionDecision`/`reason`, or exit code 2 (block + stderr).
    We use stdout JSON for ask/allow, exit 2 for hard block."""
    if decision == "deny":
        sys.stderr.write(f"[paarth-safety] BLOCKED: {reason}\n")
        sys.exit(2)
    out = {
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": decision,
            "permissionDecisionReason": reason,
        }
    }
    sys.stdout.write(json.dumps(out))
    sys.stdout.write("\n")
    sys.exit(exit_code)


def main() -> None:
    if HOOK_ID in disabled_hooks():
        emit("allow", f"{HOOK_ID} disabled via PAARTH_DISABLED_HOOKS")
        return

    if os.environ.get("PAARTH_SAFETY") == "off":
        emit("allow", "safety gate disabled via PAARTH_SAFETY=off")
        return

    try:
        raw = sys.stdin.read()
        payload = json.loads(raw) if raw.strip() else {}
    except json.JSONDecodeError:
        # Malformed input — don't block, let Claude handle it.
        emit("allow", "malformed hook input")
        return

    tool_name = payload.get("tool_name") or payload.get("toolName") or ""
    tool_input = payload.get("tool_input") or payload.get("toolInput") or {}
    session_id = session_id_of(payload)

    label: str | None = None
    path = ""

    if tool_name == "Bash":
        cmd = tool_input.get("command", "") or ""
        record_bash_reads(session_id, cmd)
        risky, _kind = classify_bash(cmd)
        label = risky
        scan_text = cmd
    elif tool_name in ("Read", "Grep", "Glob"):
        # PreToolUse matcher shipped in hooks.json/install.sh today does not
        # route these to paarth-safety.py — see module docstring. Handled
        # here so tracking works the moment a profile widens the matcher.
        read_path = (
            tool_input.get("file_path")
            or tool_input.get("filePath")
            or tool_input.get("path")
            or tool_input.get("notebook_path")
            or ""
        )
        record_read(session_id, read_path)
        emit("allow", "tool not gated")
        return
    elif tool_name in ("Edit", "Write", "MultiEdit", "NotebookEdit"):
        path = tool_input.get("file_path") or tool_input.get("filePath") or ""
        label = classify_path(path)
        scan_text = path
    else:
        emit("allow", "tool not gated")
        return

    if not label:
        if tool_name in ("Edit", "Write", "MultiEdit", "NotebookEdit"):
            reason = gateguard_reason(session_id, tool_name, path)
            if reason:
                emit("ask", reason)
                return
        emit("allow", "no risky pattern matched")
        return

    allowed = load_allow_patterns()
    if is_pre_approved(scan_text, allowed):
        emit("allow", f"pre-approved override matched ({label})")
        return

    # Default: ask the user. Use deny only for absolute red lines.
    if label == "fork bomb" or label.startswith("dd to raw disk") or "mkfs" in label:
        emit("deny", f"paarth-safety refuses: {label}")
        return

    emit("ask", f"paarth-safety: {label} — confirm before proceeding")


if __name__ == "__main__":
    main()
