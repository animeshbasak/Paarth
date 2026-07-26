# Skill Deprecation & Migration Policy

> Adapted from ECC's v1→v2 lifecycle. A deprecated skill is *retired in place*, never
> silently deleted — so nothing that referenced it breaks without warning, and the
> router can steer away from it deliberately.

## Lifecycle

A skill moves through three states, tracked in its `SKILL.md` frontmatter under
`metadata.status`:

| Status | Meaning | Router behavior |
|---|---|---|
| `active` | Normal, routable. | Eligible for chains. |
| `deprecated` | Superseded; kept for reference + back-compat. | **Refused** — the classifier will not route to it; it points callers at the replacement. |
| *(removed)* | File deleted after the grace window. | N/A |

## How to deprecate a skill

1. **Keep the file.** Do not delete `skills/<name>/SKILL.md`.
2. **Flip status** in frontmatter:
   ```yaml
   metadata:
     origin: <unchanged>
     status: deprecated
     deprecated_in: "4.1.0"          # version where it was deprecated
     replaced_by: <new-skill-name>   # omit if simply retired
   ```
3. **Rewrite the body to a pointer.** Replace the procedure with a short note:
   > **Deprecated in 4.1.0.** Use [[<replacement>]] instead. This file remains for
   > back-compat until 4.3.0.
4. **Update references.** Grep the corpus for `[[<name>]]` and the classifier
   `rules.yaml` for the skill id; repoint them at the replacement.
5. **Record it** in `CHANGELOG.md` under the deprecating release.

## Grace window

A `deprecated` skill is removed **no sooner than 2 minor versions** after
`deprecated_in` (e.g. deprecated in 4.1.0 → eligible for deletion in 4.3.0). This
gives external installs and muscle-memory time to migrate.

## Router enforcement

The classifier and `paarth` router must treat `status: deprecated` as non-routable:
skip it when composing chains, and if a user explicitly names it, answer with the
`replaced_by` skill plus a one-line deprecation notice. `bin/paarth-validate` enforces
that `status` is one of `active | deprecated`; a future check can assert every
`deprecated` skill body contains a pointer line.

## Removal checklist

- [ ] `deprecated_in` + 2 minor versions have elapsed
- [ ] No `[[name]]` references remain in skills, rules, or docs
- [ ] Not present in `rules.yaml` routing chains
- [ ] `CHANGELOG.md` notes the removal
- [ ] `bin/paarth-catalog --write` run afterward so counts stay honest
