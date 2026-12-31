# R5 — Vertical Slice Architecture

## Principle

Group code by feature and role, not by technical layer: bad — `domain/rotator`,
`services/rotator`; good — `rotator/parser.ts`, `rotator/handler.ts`. All code for a
feature lives in one package, internally separated by role within it. Package names
are flatcase domain vocabulary — never a layer or role name.

## Why

Horizontal layering scatters one feature across `handlers/`, `services/`,
`domain/` — understanding or changing the feature means touching N directories, and
every feature couples to every other through the shared layer packages. Layer
packages also accrete: `services/` grows a file per feature until nobody owns its
API. A vertical slice colocates the whole behavior: it can be read top to bottom,
extracted or deleted as a unit, and worked on in parallel without cross-team merge
conflicts. The slice's internal files are named by role (`parser.ts`, `handler.ts`,
`repository.ts`), so the layer separation survives — inside the feature boundary
instead of above it.

## Canonical example

### Before — feature scattered across layers

```
src/
├── components/
│   └── SnapshotsTable.tsx
├── hooks/
│   └── useSnapshots.ts
├── services/
│   └── snapshotsApi.ts
├── types/
│   └── snapshot.ts
└── pages/
    └── SnapshotsPage.tsx
```

Changing the snapshots feature touches five directories; the `hooks/` and `services/`
surfaces are the union of every page's hooks and services; `components`, `hooks`,
`services` and `types` are role names that describe no domain at all.

### After — one slice, roles inside

```
src/pages/Snapshots/
├── SnapshotsPage.tsx          # the route's component: the story
├── SnapshotsTable.tsx         # role: presentation
├── useSnapshots.ts            # role: server state (the query hook)
├── snapshotsApi.ts            # role: HTTP, over apiClient
├── snapshot.ts                # domain type + parseSnapshot
├── SnapshotsPage.module.scss  # role: styles
└── SnapshotsPage.test.tsx     # MSW handlers answer the real fetch
```

The whole feature is one `ls`. Each type with logic sits in its own module named
after the type; the folder name is the feature's domain word, and file names carry
the roles. The router imports `SnapshotsPage` and nothing else from the folder, so
the module split inside it is private to it. Top-level `components/`, `hooks/`,
`services/` and `types/` hold only what two pages share — `apiClient`, the
`renderWithProviders` helper, the `Device` type both the Devices and the Alerts page
read.

## Design guidance

### Package naming method

- **Flatcase**: `wekatrace`, never `wekaTrace` or `weka_trace`.
- **Domain vocabulary, not a single noun**: a package name should have room for
  siblings — `networking` can grow ports, addresses, CIDRs; `kubeport` is a
  vocabulary of one. (This is rung 3 of `R4-code-placement.md`; the placement ladder
  lives there — cite it, don't re-derive it.)
- **Never a role name**: `util`, `utils`, `helpers`, `common`, `shared`, `misc`,
  `domain`, `services` — a role describes no domain and becomes a dumping ground.
- **Avoid stdlib/common-library collisions**: `metrics` forces aliases on every
  importer; prefer a specific name like `wekametrics`.
- **Ergonomic symbols**: the package provides context — `rotator.Parser`, not
  `rotator.RotatorParser`; `version.Info`, not `version.VersionInfo`.

### Inside the slice

Separate by role and responsibility within the feature package: `parser.ts`,
`handler.ts`, `repository.ts`. Each type of the feature's API with logic gets its own file
named after the type. A juicy helper that the feature keeps out of its API goes to
rung 2 of `R4-code-placement.md`. When a second package imports a concern, the
concern moves to a shared domain package (rung 3) — placement is R4's decision.

### Migration template

Propose vertical slices for new code. In a repository with a layered layout, the
user decides the shape of new code. Until the user agrees to slices, new code follows
the layout of the code next to it. Existing code moves only on the user's request.

The architecture doc is the first of these that exists: an `architecture.md`, a doc
under `docs/` that describes the layout, `docs/architecture/vertical-slice-migration.md`,
`CLAUDE.md` or `README.md`. Write the user's decision there. When none exists,
propose `docs/architecture.md` to the user. A decision in the architecture doc is the
rule: follow it, and do not ask again. Review and analysis only report; they write no
decision.

After the user agrees, existing layer-structured code migrates one feature at a time,
and never leaves one feature in both shapes. Track the migration in `docs/architecture/vertical-slice-migration.md`:

```markdown
# Vertical Slice Migration Plan
## Current State: [horizontal/mixed description]
## Target: Vertical slices in internal/[feature]/
## Strategy: New features vertical, refactor existing incrementally
## Progress: [x] rotator (this PR), [ ] health, [ ] verification
```

Per feature: create `internal/<feature>/`, move the feature's files from each layer
directory into it (renamed by role: `rotator_service.ts` → `service.ts`), fix
imports, delete the emptied layer files. **Never mix**: `rotator/service.ts` and
`services/rotator_service.ts` must not coexist for the same feature.

### Advisory posture

Architecture findings advise, they don't block: a team may accept horizontal
layering for real reasons (time constraints, an agreed convention). The finding's
job is evidence and a migration path, not a veto. Role-named packages, by contrast,
are never acceptable (`R4-code-placement.md`).

## Fix pattern

- **Slice out a feature**: only after the user agrees, apply the migration template
  above — one feature per iteration, each iteration a working, deployable state.
- **Rename layer files by role during the move**: `<feature>_service.ts` →
  `service.ts`; the package name now carries the feature.
- **Split a generic package by owner**: for each symbol in a `util`/`common`
  package, find its real feature or domain vocabulary and move it there
  (`R4-code-placement.md` decides which rung).
- Forward design of a new slice's packages and types: @code-designing.

## Falsifying questions

Answer each with evidence (`file:line`, command output) — never a bare verdict.

1. **Is any directory named after a layer or role?**
   Detect-path: `(^|/)(util[^/]*|helpers|common|shared|misc|lib|models|store|repositories)/|(^|/)(src/)?(components|hooks|services|types)/`
   Detection: any scope path under a role-named directory (the first form) or
   under a top-level layer directory (the second). A top-level layer may hold what
   two pages share, so for the second form count importers per file —
   `grep -rln "from '.*<module>'" --include='*.ts' --include='*.tsx' --exclude-dir=node_modules src | wc -l`
   — and the hit is the file with one importer.
   Violation: any hit in the first form, and any single-importer file in the second
   — the directory describes a role, not a domain.
   A layer name (`services`, `handlers`, `models`, `repositories`, `domain`) is a
   violation only when the architecture doc records that new code is sliced.
   Otherwise it is a proposal to the user, and the fix moves nothing. A role name
   (`util`, `helpers`, `common`, `shared`, `misc`) is always a violation.

2. **Is one feature's code spread across ≥2 layer directories?**
   Detect: judgment
   Detection: for each feature noun in the diff,
   `grep -rli '<feature>' --include='*.ts' --include='*.tsx' --exclude-dir=node_modules src | xargs -n1 dirname | sort -u`
   — count distinct layer-named directories.
   Violation: the same feature living in `components/`, `hooks/`, `services/` and
   `types/` — four top-level directories for one page — it is horizontally
   scattered.
   This is a violation only when the architecture doc records that new code is
   sliced. Otherwise it is a proposal to the user, and the fix moves nothing.

3. **Does the diff add a new file into a layer directory instead of a slice?**
   Detect: judgment
   Detection: the diff's added files (`new file mode` in the patch) — check each
   new path's directory against the layer names above. A new `src/types/<feature>.ts`
   is the models red zone: a type one page reads belongs beside that page's parser.
   Violation: new feature code placed in a layer directory, when the repository's
   architecture doc records that new code is sliced. With no recorded decision, the
   placement is a proposal to the user, not a violation. Q5 asks for the record.

4. **Do both shapes coexist for one feature?**
   Detect: judgment
   Detection: `ls src/pages/<Feature>/ src/hooks/ src/services/ 2>/dev/null | grep -i <feature>`
   Violation: `pages/Snapshots/useSnapshots.ts` alongside `hooks/useSnapshots.ts`,
   or `pages/X/` with `services/xApi.ts` plus `hooks/useX.ts` still in place — the
   never-mix rule; finish the feature's migration in this change or don't start it.

5. **Is a mixed-architecture repo missing its migration plan?**
   Detect: judgment
   Detection: layer directories exist alongside page folders, and
   no architecture doc (R5's list) records the shape of new code.
   Violation: mixed state with no recorded decision on the shape of new code — ask
   the user, then write the answer to the architecture doc.
   With no recorded decision this stays a proposal: only the user makes the
   decision. In a run where no user can answer, report it and write no decision.

6. **Is any file over the file-length limit?**
   Detect-script: ldd-lint file-length --measure-held
   Detection: the gap linter counts the lines of each source file in the scope.
   The limit is the repository's `sonarjs/max-lines` where it sets one, else
   450 code lines. Where the repository's linter holds the rule, the row is measured
   against that rule's limit and names the rule. The linter stays the enforcer.
   Violation: a file over the limit standing in for the whole slice, or a
   `max-lines` directive silencing the rule (the suppression row carries
   directives) — a `Performance.tsx` of 1,199 lines holding the page, its hooks, its
   API calls and its types in one module. Split it by role inside the page folder.
   Report first a long file that the diff adds a function, a type or a constant to, also
   when the file was long before the diff. Name the added code. When it is about another
   subject, the finding is R4 Q7's: cite it there, and the file does not grow. When it
   fits, the fix is Split the Container (`R4-code-placement.md`, The size check). List the groups
   that the file holds, give the package its name and each file its name, and say which
   file gets the added code. A change inside an existing function is not an addition.

7. **Is any directory over the file-count limit?**
   Detect-script: ldd-lint package-size --over-limit
   Detection: the gap linter counts the source files of each directory in the scope,
   leaving out test, generated and story files and index modules. The limit is
   `package_max_files` in `.ldd-lint.yaml`, else 13 files.
   Violation: a directory at or over the limit — decompose it into sub-directories
   with the refactoring skill's package-decomposition procedure. The warning zone is
   not a review finding.
