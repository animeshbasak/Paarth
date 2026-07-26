---
name: safety
description: Reversibility gate for destructive/irreversible actions — confirm before, never bypass the seatbelt
scope: always
---

# Safety

Before any action, ask: **can this be undone?** If not, that's the gate —
not the specific command.

## Always confirm before running (irreversible or outward-facing)

- Destructive filesystem ops: `rm -rf`, `sudo rm`, `chmod -R 777`, `dd` to a
  raw disk, `mkfs`.
- Destructive git: `push --force`, `reset --hard`, `clean -f`,
  `checkout .` / `restore .`, `branch -D`, `commit --amend`,
  `rebase -i`, `--no-verify`.
- Destructive data: unbounded `DROP`/`TRUNCATE`/`DELETE FROM` (no `WHERE`),
  unbounded `UPDATE` (no `WHERE`).
- Rollbacks/downgrades: `migrate down`, `migration:rollback`,
  `npm uninstall`, `pip uninstall`.
- Mass process/network kill: `kill -9`, `pkill -9`; network egress to
  non-localhost when running in local-only mode.
- Edits to sensitive paths: `.env*`, SSH/AWS keys, `.pem`/`.key`, `/etc`,
  `/System`, `.netrc` — blocked outright unless pre-authorized.

These map to three decisions: **allow** (pre-authorized), **ask** (default
for the list above), **deny** (sensitive paths, sandbox-escape flags).

## Never do, no exceptions

- Never run `--dangerously-skip-permissions`. Use allowlists instead.
- Never skip hooks (`--no-verify`) or bypass signing unless the user
  explicitly asked for it in this session.
- Never force-push to `main`/`master` without explicit user instruction —
  warn first even then.
- Never treat "the user seems to want this fast" as consent for a
  destructive op. Only an explicit instruction or a permission-system
  allow is consent.

## Pre-authorization

An action is pre-approved only via: `~/.paarth/safety/allow.txt` (regex
per line), a CLAUDE.md "PAARTH Safety Allow" bullet, or
`settings.local.json` `permissions.allow`. Nothing else counts —
not a prior similar command in this session, not "I already asked once."

## Rewind over correct

When a path goes wrong, rewind (`/rewind`, Esc Esc) rather than layering a
correction on top. Corrections leave failed attempts in context and
degrade later decisions.
