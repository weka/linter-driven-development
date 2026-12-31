| Linter failure | Route |
|---|---|
| `gocyclo` / `cyclop` | rules/R3-storifying.md (via @refactoring) |
| `gocognit` | rules/R3-storifying.md (via @refactoring) |
| `funlen` | rules/R3-storifying.md (via @refactoring) |
| `nestif` | rules/R3-storifying.md (via @refactoring) |
| `maintidx` | rules/R3-storifying.md + rules/R1-primitive-obsession.md |
| `dupl` | rules/R1-primitive-obsession.md (extract shared type/logic); duplicated switches on one discriminator → rules/R11-conditional-dispatch.md |
| `exhaustive` (missing enum cases) | rules/R11-conditional-dispatch.md (via @refactoring) |
| revive `file-length-limit`; `scripts/ldd-lint.sh file-length` and `package-size` findings | rules/R5-vertical-slice.md |
| `gochecknoglobals` / `gochecknoinits` | rules/R8-no-globals.md |
| `ireturn` / interface lint on single-impl interfaces | rules/R6-test-only-interfaces.md |
| `go test -race` failures; `govet` `copylocks` | rules/R10-concurrency-safety.md (via @refactoring) |
| `errorlint` on an infrastructure error matched above its adapter; `scripts/ldd-lint.sh error-text` findings | rules/R13-error-invariants.md (Move Function into the adapter; Parallel Change when callers branch on it) |
| `nilnil` | rules/R2-self-validating-types.md (Separate Failure from Absence) |
| `nilerr` | rules/R13-error-invariants.md (Log at the Owner) |
| `goconst` (enum-shaped strings) | rules/R1-primitive-obsession.md ("Name enum strings" move) |
