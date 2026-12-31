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
   {{.FileMaxLines}} code lines. Where the repository's linter holds the rule, the row is measured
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
   `package_max_files` in `.ldd-lint.yaml`, else {{.PackageMaxFiles}} files.
   Violation: a directory at or over the limit — decompose it into sub-directories
   with the refactoring skill's package-decomposition procedure. The warning zone is
   not a review finding.
