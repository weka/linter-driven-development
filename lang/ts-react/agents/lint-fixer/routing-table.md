| Linter failure | Route |
|---|---|
| `sonarjs/cognitive-complexity` / `sonarjs/cyclomatic-complexity` / `sonarjs/max-lines-per-function` | rules/R3-storifying.md (via @refactoring) |
| `sonarjs/nested-control-flow` / `sonarjs/no-nested-conditional` / `sonarjs/no-nested-functions` / `sonarjs/expression-complexity` / `sonarjs/elseif-without-else` | rules/R3-storifying.md (via @refactoring) |
| `react/no-unstable-nested-components` | rules/R3-storifying.md (via @refactoring); the extracted component is placed per rules/R4-helper-placement.md |
| `max-params` | rules/R1-primitive-obsession.md (Introduce Parameter Object — a `readonly` props/options type) |
| `sonarjs/no-duplicate-string` on an enum-shaped literal / `no-magic-numbers` on a domain value / `sonarjs/max-union-size` | rules/R1-primitive-obsession.md ("Name enum strings" move, or a named type) |
| A tuple return (`[T, boolean]`, `[Data, Error]`); a `Record<string, string>`, `string[]` or `Map` of primitives crossing a function boundary or nested in a type (review-only — no ESLint rule) | rules/R1-primitive-obsession.md ("Name the Container" move — Q7 nested, Q8 flat across a boundary) |
| `sonarjs/no-identical-functions` | rules/R1-primitive-obsession.md (extract shared type/logic); duplicated `switch`/if-chains on one discriminant → rules/R11-conditional-dispatch.md |
| `sonarjs/max-lines`; `scripts/ldd-lint.sh file-length` and `package-size` findings | rules/R5-vertical-slice.md |
| `react/no-multi-comp` | rules/R5-vertical-slice.md (one component per file; the page folder decides where the second goes) |
| `@typescript-eslint/no-explicit-any` / `@typescript-eslint/no-unsafe-*` / `@typescript-eslint/no-non-null-assertion` / `@typescript-eslint/no-unnecessary-condition` at a boundary | rules/R2-self-validating-types.md (parse at the boundary — a guard, not an assertion) |
| `@typescript-eslint/switch-exhaustiveness-check` / `sonarjs/no-nested-switch` / `sonarjs/max-switch-cases` / `sonarjs/no-small-switch` | rules/R11-conditional-dispatch.md (via @refactoring) |
| `react-hooks/exhaustive-deps` / `react-hooks/set-state-in-effect` / `@typescript-eslint/no-floating-promises` (mechanical when the fix is `await`, or `void` only at an entry point for genuinely fire-and-forget work; otherwise here) / `@typescript-eslint/no-misused-promises` / `promise/catch-or-return` | rules/R10-concurrency-safety.md (via @refactoring) |
| `react/no-array-index-key` when the item has no id field | rules/R1-primitive-obsession.md (the list element has no identity — a missing type, not a key problem) |
| `jsx-a11y/click-events-have-key-events` / `no-static-element-interactions` / `interactive-supports-focus` when the honest fix is `role` + `tabIndex` + `onKeyDown` on a non-interactive element | escalate — a design question for the component |
| `import/no-mutable-exports` / `no-restricted-syntax` on `import.meta.env` outside the config module | rules/R8-no-globals.md |
| `sonarjs/no-ignored-exceptions`; `@typescript-eslint/consistent-type-assertions` on a caught error; `no-restricted-syntax` on an error's `message`, `String(error)` or `JSON.stringify(error)` | rules/R13-error-invariants.md (Extract Gateway: the API client throws `AppError`; the view shows text from the kind table) |
| `@typescript-eslint/consistent-type-assertions` elsewhere; `@typescript-eslint/only-throw-error` / `@typescript-eslint/prefer-promise-reject-errors` / `@typescript-eslint/use-unknown-in-catch-callback-variable` | rules/R2-self-validating-types.md (parse at the boundary; throw only `Error` subclasses) |
| `no-param-reassign` / `sonarjs/prefer-read-only-props` / `react/no-direct-mutation-state` | rules/R12-mutation-discipline.md |
| a `vi.mock` of an internal module (review-only) | rules/R6-test-only-interfaces.md |
