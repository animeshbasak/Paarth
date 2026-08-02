#!/usr/bin/env python3
# paarth-session-start.py — SessionStart hook
#
# Fires once when a Claude Code session starts. Loads lightweight context
# the brain wants available without paying the full mempalace wake cost.
#
# Outputs a small JSON `additionalContext` block that Claude Code injects
# into the session as a system reminder.
#
# Cheap by design: no network, ~50 lines of context max. The one exception is
# the OmniRoute supervisor-liveness check (see _supervisor_live below), which
# shells out to a local, no-network `bash -c` invocation on a short timeout —
# this is the one shared platform adapter (I5) other omni scripts already use
# for the identical check, so this hook mirrors it instead of re-implementing
# proc_start_time/boot_id parsing a second time in Python (drift risk). Never
# add a network call here — see architecture/LLD-omniroute.md §3a, which
# scopes this hook's OmniRoute checks exactly and treats any future network
# call as a scope violation, not a bug fix.

from __future__ import annotations

import datetime as dt
import json
import os
import shlex
import shutil
import subprocess
import sys
from pathlib import Path


def _flag_off(name: str) -> bool:
    return os.environ.get(name, "1").lower() in ("0", "false", "off")


def est_tokens(s: str) -> int:
    # Rough chars/4 heuristic — good enough for budget gating, no tokenizer dep.
    return max(1, len(s) // 4)


def read_or_empty(path: Path, max_bytes: int = 4096) -> str:
    try:
        if not path.exists():
            return ""
        return path.read_text(encoding="utf-8", errors="ignore")[:max_bytes]
    except Exception:
        return ""


def routes_summary(routes_path: Path, n: int = 5) -> str:
    text = read_or_empty(routes_path, 16_384)
    if not text.strip():
        return ""
    lines = [ln for ln in text.splitlines() if ln.strip()][-n:]
    out: list[str] = []
    for ln in lines:
        try:
            r = json.loads(ln)
        except Exception:
            continue
        chain = " → ".join(r.get("chain", [])) or "-"
        out.append(f"  - {r.get('ts','')[:16]} [{r.get('outcome','?')}] {chain}")
    if not out:
        return ""
    return f"Recent routes (last {len(out)}):\n" + "\n".join(out)


# ── OmniRoute validation (LLD-omniroute.md §3a — exactly 3 local checks) ──

OMNI_SHUTDOWN_MESSAGE = "OmniRoute was force-stopped. Run: paarth-omni up"
OMNI_SUPERVISOR_DOWN_MESSAGE = (
    "OmniRoute is enabled but its supervisor is not running. Run: paarth-omni up"
)


def _read_stdin_payload() -> dict:
    try:
        raw = sys.stdin.read()
    except Exception:
        return {}
    if not raw or not raw.strip():
        return {}
    try:
        data = json.loads(raw)
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


def _session_id_of(payload: dict) -> str:
    # Same lookup order as hooks/paarth-safety.py's session_id_of(): Claude
    # Code's own stdin payload first (universal across hook events), then
    # PAARTH_SESSION_ID (set by paarth-code only for omni-launched sessions,
    # per LLD §7) as a fallback.
    for key in ("session_id", "sessionId"):
        v = payload.get(key)
        if v:
            return str(v)
    return os.environ.get("PAARTH_SESSION_ID", "")


def _find_omni_lib_sh() -> Path | None:
    # hooks/ is `cp`-installed into ~/.claude/ by install.sh, so this file's
    # own location cannot be trusted to find the repo checkout in production
    # (unlike bin/ scripts, which stay in the repo and are added to PATH —
    # see project memory "PAARTH bin must be on PATH"). Resolve the repo root
    # via `paarth-omni`'s location on PATH first, mirroring bin/paarth-omni's
    # own REPO_ROOT logic; fall back to this file's own location for the
    # repo-checkout/test case where the hook runs in place.
    candidates: list[Path] = []
    configured_adapter = os.environ.get("PAARTH_OMNI_ADAPTER_DIR", "")
    if configured_adapter:
        candidates.append(Path(configured_adapter) / "lib.sh")
    omni_bin = shutil.which("paarth-omni")
    if omni_bin:
        bin_dir = Path(omni_bin).resolve().parent
        candidates.append(
            bin_dir.parent / "adapters" / "omniroute" / "lib.sh"
        )
        candidates.append(
            bin_dir.parent / "share" / "paarth" / "adapters" / "omniroute" / "lib.sh"
        )
    candidates.append(
        Path.home() / ".local" / "share" / "paarth" / "adapters" / "omniroute" / "lib.sh"
    )
    candidates.append(Path(__file__).resolve().parent.parent / "adapters" / "omniroute" / "lib.sh")
    for c in candidates:
        try:
            if c.is_file():
                return c
        except Exception:
            continue
    return None


def _supervisor_live(lib_sh: Path, lock_dir: Path) -> bool | None:
    # Returns True (live) / False (stale or absent) / None (indeterminate —
    # e.g. bash missing, lib.sh failed to source, timeout). None is never
    # surfaced as a notice: an indeterminate check must not produce a false
    # claim either way.
    if not lock_dir.is_dir():
        return False
    pid_f, start_f, boot_f = lock_dir / "pid", lock_dir / "start", lock_dir / "boot"
    script = (
        f"source {shlex.quote(str(lib_sh))} >/dev/null 2>&1 || exit 2\n"
        f'pid=$(cat {shlex.quote(str(pid_f))} 2>/dev/null)\n'
        f'[ -z "$pid" ] && exit 1\n'
        f'start=$(cat {shlex.quote(str(start_f))} 2>/dev/null)\n'
        f'boot=$(cat {shlex.quote(str(boot_f))} 2>/dev/null)\n'
        f'omni_is_stale "$pid" "$start" "$boot" && exit 1 || exit 0\n'
    )
    try:
        result = subprocess.run(
            ["bash", "-c", script], capture_output=True, timeout=2
        )
    except Exception:
        return None
    if result.returncode == 0:
        return True
    if result.returncode == 1:
        return False
    return None


def _replay_notices(omni_home: Path, session_id: str) -> str:
    # Only ever this session's own notices file — never another session's
    # (I11). Unread entries are appended to a `.notices.read` sibling file
    # (audit trail) and the unread file is removed so the next session start
    # doesn't replay the same entries again.
    if not session_id:
        return ""
    notices_path = omni_home / "sessions" / f"{session_id}.notices"
    text = read_or_empty(notices_path, 8192)
    if not text.strip():
        return ""
    lines = [ln for ln in text.splitlines() if ln.strip()]
    try:
        read_path = omni_home / "sessions" / f"{session_id}.notices.read"
        with open(read_path, "a", encoding="utf-8") as f:
            f.write(text if text.endswith("\n") else text + "\n")
        notices_path.unlink()
    except Exception:
        pass
    return "OmniRoute notices:\n" + "\n".join(f"  - {ln}" for ln in lines)


def main() -> None:
    if os.environ.get("PAARTH_SAFETY") == "off":
        sys.exit(0)
    # Dedicated kill-switch for this hook's injection (PAARTH_SAFETY above
    # kept for back-compat).
    if _flag_off("PAARTH_SESSION_CONTEXT"):
        sys.exit(0)

    payload = _read_stdin_payload()

    home = Path.home()
    state = home / ".paarth"
    routes = state / "brain" / "routes.jsonl"
    local_only = state / "local-only"
    omni_home = state / "omni"

    parts: list[str] = []
    parts.append(
        f"## PAARTH context\n"
        f"Date: {dt.date.today().isoformat()}\n"
        f"Backend mode: {'local-only' if local_only.exists() else 'mixed'}"
    )
    # Adaptive injection budget: shrink the routes list until the whole block
    # fits PAARTH_INJECT_BUDGET_TOKENS (chars/4 estimate). Disable with
    # PAARTH_INJECT_BUDGET=0|false|off.
    budget_on = not _flag_off("PAARTH_INJECT_BUDGET")
    try:
        budget = int(os.environ.get("PAARTH_INJECT_BUDGET_TOKENS", "600"))
    except ValueError:
        budget = 600
    remaining = budget - est_tokens(parts[0])

    for n in (5, 3, 1, 0):
        rs = routes_summary(routes, n=n) if n else ""
        if not budget_on or not rs or est_tokens(rs) <= remaining:
            break
    if rs:
        parts.append(rs)

    # ── OmniRoute checks (LLD-omniroute.md §3a) — exactly 3, all local/no-network.
    stop = False
    stop_reason = ""
    shutdown_marker = omni_home / "shutdown.marker"
    if shutdown_marker.exists():
        # Check 1: an administrator explicitly force-stopped omni — hard-stop
        # the session rather than let it silently proceed (G6, I12).
        parts.append(OMNI_SHUTDOWN_MESSAGE)
        stop = True
        stop_reason = OMNI_SHUTDOWN_MESSAGE
    elif (omni_home / "enabled").exists():
        # Check 2: supervisor identity liveness — informational only, never
        # blocking. Skipped entirely when omni mode isn't active.
        lib_sh = _find_omni_lib_sh()
        if lib_sh is not None:
            live = _supervisor_live(lib_sh, omni_home / "supervisor.lock")
            if live is False:
                parts.append(OMNI_SUPERVISOR_DOWN_MESSAGE)
            # live is True or None (indeterminate) -> no notice, never a false positive.

    # Check 3: unread notices for THIS session's own uuid only — always runs
    # (independent of the other two), informational only.
    notices_text = _replay_notices(omni_home, _session_id_of(payload))
    if notices_text:
        parts.append(notices_text)

    body = "\n\n".join(parts)
    out = {
        "hookSpecificOutput": {
            "hookEventName": "SessionStart",
            "additionalContext": body,
        }
    }
    if stop:
        # G6, confirmed live against Claude Code docs: `continue: false` is a
        # top-level, universal hook field (sibling to hookSpecificOutput) that
        # hard-stops the session. Only used for the shutdown-marker case.
        out["continue"] = False
        out["stopReason"] = stop_reason
    sys.stdout.write(json.dumps(out))
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
