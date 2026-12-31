Normative linter→rule routing. (The lint-fixer agent embeds a compact copy of this
table in `../../agents/lint-fixer.md` — keep them consistent.)

| Linter failure | Route |
|---|---|
| `gocyclo` / `cyclop` | `../../rules/R3-storifying.md` |
| `gocognit` | `../../rules/R3-storifying.md` |
| `funlen` | `../../rules/R3-storifying.md` |
| `nestif` | `../../rules/R3-storifying.md` |
| `maintidx` | `../../rules/R3-storifying.md` + `../../rules/R1-primitive-obsession.md` |
| `dupl` | `../../rules/R1-primitive-obsession.md` (extract shared type/logic); duplicated blocks that switch on the same kind/type discriminator → `../../rules/R11-conditional-dispatch.md` |
| `exhaustive` (missing enum cases in a switch, and in a map where the repository turns that on) | `../../rules/R11-conditional-dispatch.md` — handle the case at the single dispatch site; a second switch appearing is the R11 violation itself |
| revive `file-length-limit`; `scripts/ldd-lint.sh file-length`, `package-size` and `check-file-growth.sh` findings | `../../rules/R5-vertical-slice.md` — mechanics in `<file_and_package_routing>`, `sed -n '/^## File and package routing/,/^## Preparatory mode/p'` over this skill's `reference.md` |
| `nilnil` | `../../rules/R2-self-validating-types.md` — Separate Failure from Absence: a named result for the absence, or an error when the caller needs the value |
| `gochecknoglobals` / `gochecknoinits` | `../../rules/R8-no-globals.md` |
| `ireturn` / interface lint on single-impl interfaces | `../../rules/R6-test-only-interfaces.md` |
| `go test -race` failures; `govet` `copylocks` | `../../rules/R10-concurrency-safety.md` |
| `errorlint`; `scripts/ldd-lint.sh error-text` findings | `../../rules/R13-error-invariants.md` — `%w`, `errors.Is` and `errors.As` in place when the error is the package's own; a match on an infrastructure error above its adapter is Move Function into the adapter, and the Parallel Change when callers branch on it |
| `nilerr` | `../../rules/R13-error-invariants.md` — Log at the Owner: return the error, or handle it where the nil is the decision |
| A response, message or rendered text built from an error's text; a secret in an error or a log line; an error returned for a state the code's own types make impossible (review-only) | `../../rules/R13-error-invariants.md` — Map at the Edge; Introduce a Redacting Type; Replace Error with Crash |
| `rowserrcheck`, `sqlclosecheck`, `bodyclose` | Mechanical — close in a `defer` right after the error check; check `rows.Err()` after the loop |
| `wrapcheck`, `errcheck`, `goconst`, revive `early-return`, renames | Mechanical — fix directly (wrap with the style the package already uses, such as `fmt.Errorf("context: %w", err)`, never a second one, handle the error, extract constant, invert & return early). Enum-shaped `goconst` strings → R1's "Name enum strings" move. |
