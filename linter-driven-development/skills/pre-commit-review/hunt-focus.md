# Pre-Commit Review — Hunt focus

Step 1 reads this file whole, after the detection pass prints the counts table.

## Hunt focus

What each hunter is after — the detection pass's map of the rules. The counts table
step 1 printed says which families had hits; four hunters at most, one per family
with a hit, each given every rule file of its family and the family's rows of the
hits table: **types** (R1, R2, R11, R12), **structure** (R3, R4, R5), **tests and
dependencies** (R6, R7, R8, R10) and **documentation** (R9, beside the comment
critic):

| Rule | Family | File | Hunt focus |
|------|--------|------|------------|
| R1 | types | `../../rules/R1-primitive-obsession.md` | domain concepts as raw primitives; sentinel returns; ceremony wrappers (inverse) |
| R2 | types | `../../rules/R2-self-validating-types.md` | invalid-state construction; defensive re-checks; the missing value returned where a real value is expected |
| R3 | structure | `../../rules/R3-storifying.md` | mixed abstraction levels; comments naming unextracted blocks |
| R4 | structure | `../../rules/R4-helper-placement.md` | helper visibility/placement off the placement ladder |
| R5 | structure | `../../rules/R5-vertical-slice.md` | horizontal layering; role-named packages; files over the length limit, directories over the file-count limit |
| R6 | tests and dependencies | `../../rules/R6-test-only-interfaces.md` | interfaces whose only second implementer is a test double |
| R7 | tests and dependencies | `../../rules/R7-test-placement.md` | tests reaching privates; success-or-error flag conditionals; wrong-rung tests; sleeps; untriaged mutation survivors on a leaf type |
| R8 | tests and dependencies | `../../rules/R8-no-globals.md` | package-level state; library code manufacturing its own root cancellation |
| R9 | documentation | `../../rules/R9-repo-brain.md` | orphan docs; broken doc edges (both directions); WHAT-comments on exported API; unwired root; bundle-contract breaks (missing frontmatter, index timestamps, log.md) |
| R10 | tests and dependencies | `../../rules/R10-concurrency-safety.md` | concurrent tasks without exit paths or owners; unguarded shared-state writes; production sleeps; decorative mutexes |
| R11 | types | `../../rules/R11-conditional-dispatch.md` | one discriminator switched in ≥2 places; type switches in domain logic; unknown-kind defaults away from the boundary; flag arguments; unearned dispatch abstractions (inverse) |
| R12 | types | `../../rules/R12-mutation-discipline.md` | internal slices/maps returned by reference; constructors aliasing caller collections; query/modifier hybrids; setters around validating constructors; ceremony copies (inverse) |
